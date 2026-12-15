import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../auth/session.dart';
import '../demo/demo.dart';
import '../services/receipt_capture.dart';
import '../services/update_checker.dart';
import '../ui/theme.dart';
import '../ui/theme_settings.dart';
import '../util/format.dart';
import 'review_screen.dart';

/// 한 달 화면에서 불러올 최대 페이지 수 (페이지당 30건). 달력 점·합계를 위해 그 달 전체를 받는다.
const _maxPages = 20;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.session, this.capture});

  final Session session;
  final ReceiptCapture? capture;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final ReceiptCapture _capture = widget.capture ?? ReceiptCapture();
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _mineOnly = true;
  int? _cardFilter; // null = 모든 카드
  int? _selectedDay; // null = 그 달 전체
  List<CardTransaction> _items = [];
  bool _loading = false;
  bool _truncated = false;
  String? _error;
  int _loadSeq = 0;
  final _updater = UpdateChecker();
  AppRelease? _update; // 새 버전이 있으면 홈 위쪽에 안내
  String _version = '';

  @override
  void initState() {
    super.initState();
    _reload();
    _updater
        .currentVersion()
        .then((v) {
          if (mounted) setState(() => _version = v);
        })
        .catchError((_) {});
    if (!demoMode) _autoCheckUpdate();
  }

  Future<void> _autoCheckUpdate() async {
    final r = await _updater.check();
    if (r != null && mounted) setState(() => _update = r);
  }

  Future<void> _manualCheckUpdate() async {
    try {
      final r = await _updater.check(manual: true);
      if (!mounted) return;
      if (r == null) {
        _snack('최신 버전입니다 (v$_version)');
      } else {
        setState(() => _update = r);
        _showUpdateDialog(r);
      }
    } catch (_) {
      if (mounted) _snack('업데이트를 확인하지 못했습니다. 네트워크를 확인하세요.');
    }
  }

  Future<void> _showUpdateDialog(AppRelease r) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('새 버전 ${r.version}'),
        content: SingleChildScrollView(
          child: Text(
            [
              '지금 버전: $_version',
              if (r.notes.isNotEmpty) '\n${r.notes}',
              _updater.ios
                  ? '\nRelease 페이지에서 IPA를 받아 설치하세요 (서명되지 않은 파일이라 AltStore·Sideloadly 같은 도구로 설치).'
                  : '\nAPK를 내려받아 설치하면 로그인 상태는 그대로 유지됩니다.',
            ].join('\n'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('나중에'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
            child: Text(_updater.ios ? 'Release 열기' : '내려받기'),
          ),
        ],
      ),
    );
    if (go == true) {
      await _openUpdate(r);
    } else if (go == false) {
      await _dismissUpdate(r);
    }
  }

  Future<void> _openUpdate(AppRelease r) async {
    final ok = await launchUrl(
      // iOS는 IPA를 눌러도 바로 설치되지 않으므로 Release 페이지를 연다
      Uri.parse(_updater.ios ? r.pageUrl : (r.apkUrl ?? r.pageUrl)),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) _snack('브라우저를 열 수 없습니다: ${r.pageUrl}');
  }

  Future<void> _dismissUpdate(AppRelease r) async {
    await _updater.dismiss(r);
    if (mounted) setState(() => _update = null);
  }

  Future<void> _reload() async {
    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    final items = <CardTransaction>[];
    var truncated = false;
    try {
      var page = 1;
      while (true) {
        final res = await widget.session.api.transactions(
          year: _month.year,
          month: _month.month,
          mine: _mineOnly,
          page: page,
        );
        items.addAll(res.results);
        if (page >= res.numPages) break;
        if (page >= _maxPages) {
          truncated = true;
          break;
        }
        page++;
      }
      if (seq != _loadSeq || !mounted) return;
      setState(() {
        _items = items;
        _truncated = truncated;
      });
    } on ApiException catch (e) {
      if (seq == _loadSeq && mounted) setState(() => _error = e.message);
    } finally {
      if (seq == _loadSeq && mounted) setState(() => _loading = false);
    }
  }

  void _setMonth(DateTime m) {
    setState(() {
      _month = DateTime(m.year, m.month);
      _selectedDay = null;
      _items = [];
    });
    _reload();
  }

  Future<void> _startCapture({required bool gallery}) async {
    CapturedReceipt? receipt;
    try {
      receipt = gallery
          ? await _capture.pickFromGallery()
          : await _capture.scan();
    } catch (e) {
      _snack('카메라를 열 수 없습니다: $e');
      return;
    }
    if (receipt == null || !mounted) return;
    await _openReview(receipt);
  }

  Future<void> _openReview(CapturedReceipt? receipt) async {
    final created = await Navigator.of(context).push<CardTransaction>(
      MaterialPageRoute(
        builder: (_) => ReviewScreen(session: widget.session, receipt: receipt),
      ),
    );
    if (created != null && mounted) {
      _snack('등록했습니다: ${created.merchant} ${formatWon(created.totalAmount)}');
      _setMonth(created.usedDate);
    }
  }

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _openMenu() async {
    final user = widget.session.user;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: _Avatar(name: user?.name ?? '', size: 40),
                title: Text('${_displayName()}님'),
                subtitle: Text(
                  '${user?.username ?? ''} · ${widget.session.serverUrl}',
                ),
              ),
              const Divider(indent: 16, endIndent: 16),
              ListTile(
                leading: const Icon(Icons.edit_note_rounded),
                title: const Text('사진 없이 직접 입력'),
                onTap: () => Navigator.pop(ctx, 'manual'),
              ),
              ListTile(
                leading: const Icon(Icons.contrast_rounded),
                title: const Text('화면 모드'),
                subtitle: const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: ThemeModeSelector(),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.system_update_rounded),
                title: Text(_version.isEmpty ? '앱 버전' : '앱 버전 $_version'),
                subtitle: const Text('업데이트 확인'),
                onTap: () => Navigator.pop(ctx, 'update'),
              ),
              ListTile(
                leading: const Icon(Icons.logout_rounded),
                title: const Text('로그아웃'),
                onTap: () => Navigator.pop(ctx, 'logout'),
              ),
              const SizedBox(height: 12),
              const CompanyLogo(height: 18),
              const SizedBox(height: 6),
              Text(
                '법인카드 영수증 등록 · $appCredit',
                style: TextStyle(color: context.colors.faint, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'manual') _openReview(null);
    if (action == 'logout') _confirmLogout();
    if (action == 'update') _manualCheckUpdate();
  }

  Future<void> _confirmLogout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('로그아웃'),
        content: const Text('이 기기에서 로그아웃할까요? 다음에 다시 로그인해야 합니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
            child: const Text('로그아웃'),
          ),
        ],
      ),
    );
    if (ok == true) await widget.session.logout();
  }

  String _displayName() {
    final u = widget.session.user;
    if (u == null) return '';
    return u.name.isNotEmpty ? u.name : u.username;
  }

  /// 카드별 점 색 (회사 카드 목록 순서 기준으로 고정).
  Color _cardColor(CorporateCard? card) {
    final c = context.colors;
    if (card == null) return c.faint;
    final i = widget.session.cards.indexWhere((x) => x.id == card.id);
    return c.seriesAt(i < 0 ? card.id : i);
  }

  List<CardTransaction> get _cardFiltered => _cardFilter == null
      ? _items
      : _items.where((t) => t.card?.id == _cardFilter).toList();

  @override
  Widget build(BuildContext context) {
    final monthItems = _cardFiltered;
    final visible = _selectedDay == null
        ? monthItems
        : monthItems.where((t) => t.usedDate.day == _selectedDay).toList();
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyleFor(Theme.of(context).brightness),
      child: Scaffold(
        body: Stack(
          children: [
            RefreshIndicator(
              onRefresh: _reload,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverSafeArea(
                    bottom: false,
                    sliver: SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                      sliver: SliverList.list(
                        children: [
                          _header(monthItems),
                          if (_update != null) ...[
                            const SizedBox(height: 16),
                            _UpdateBanner(
                              release: _update!,
                              onOpen: () => _showUpdateDialog(_update!),
                              onDismiss: () => _dismissUpdate(_update!),
                            ),
                          ],
                          const SizedBox(height: 24),
                          _monthPill(),
                          const SizedBox(height: 12),
                          _MonthCalendar(
                            month: _month,
                            dots: _dotsByDay(monthItems),
                            selectedDay: _selectedDay,
                            onTapDay: (d) => setState(
                              () => _selectedDay = _selectedDay == d ? null : d,
                            ),
                          ),
                          const SizedBox(height: 16),
                          _filters(),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),
                  ..._listSlivers(visible),
                  SliverToBoxAdapter(
                    child: SizedBox(height: 120 + bottomInset),
                  ),
                ],
              ),
            ),
            // 스크롤한 내용이 상태 표시줄 아래로 비치지 않게
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: MediaQuery.paddingOf(context).top,
              child: ColoredBox(
                color: Theme.of(context).scaffoldBackgroundColor,
              ),
            ),
            // 떠 있는 하단 바 뒤로 목록이 비치지 않게 배경색으로 흐리게 덮는다
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 110 + bottomInset,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Theme.of(context).scaffoldBackgroundColor
                            .withValues(alpha: 0),
                        Theme.of(context).scaffoldBackgroundColor,
                      ],
                      stops: const [0, 0.55],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 16 + bottomInset,
              child: _bottomBar(),
            ),
          ],
        ),
      ),
    );
  }

  /// 날짜 → 그날 쓴 카드 색 (최대 3개)
  Map<int, List<Color>> _dotsByDay(List<CardTransaction> items) {
    final out = <int, List<Color>>{};
    for (final t in items) {
      final colors = out.putIfAbsent(t.usedDate.day, () => []);
      final c = _cardColor(t.card);
      if (colors.length < 3 && !colors.contains(c)) colors.add(c);
    }
    return out;
  }

  Widget _header(List<CardTransaction> items) {
    final theme = Theme.of(context);
    final c = context.colors;
    final hour = DateTime.now().hour;
    final (greetIcon, greet) = switch (hour) {
      >= 5 && < 12 => (Icons.wb_sunny_rounded, '좋은 아침이에요'),
      >= 12 && < 18 => (Icons.wb_sunny_outlined, '안녕하세요'),
      _ => (Icons.nightlight_round, '오늘도 수고했어요'),
    };
    final big = theme.textTheme.headlineSmall!;
    final faint = big.copyWith(color: c.faint);
    final total = items.fold<int>(0, (s, t) => s + t.totalAmount);
    final missing = items.where((t) => t.receiptUrl == null).length;
    final cardColors = <Color>[];
    for (final t in items) {
      final col = _cardColor(t.card);
      if (!cardColors.contains(col)) cardColors.add(col);
    }
    final who = _mineOnly ? '${_month.month}월에는 ' : '${_month.month}월 회사 전체 ';

    final List<Widget> lines;
    if (_loading && items.isEmpty) {
      lines = [Text('내역을 불러오고 있어요…', style: faint)];
    } else if (_error != null && items.isEmpty) {
      lines = [
        Text(
          _error!,
          style: big.copyWith(color: theme.colorScheme.error, fontSize: 18),
        ),
      ];
    } else if (items.isEmpty) {
      lines = [
        Text('$who아직', style: faint),
        Text('등록한 내역이 없어요.', style: faint),
      ];
    } else {
      lines = [
        Text.rich(
          TextSpan(
            style: faint,
            children: [
              TextSpan(text: who),
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: DotRow(colors: cardColors.take(4).toList(), size: 12),
                ),
              ),
              TextSpan(
                text: '${items.length}건${_truncated ? '+' : ''},',
                style: big,
              ),
            ],
          ),
        ),
        Text.rich(
          TextSpan(
            style: faint,
            children: [
              const TextSpan(text: '모두 '),
              TextSpan(text: formatWon(total), style: big),
              const TextSpan(text: ' 썼어요.'),
            ],
          ),
        ),
      ];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CompanyLogo(height: 20),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: big,
                  children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Icon(greetIcon, color: c.accent, size: 24),
                      ),
                    ),
                    TextSpan(text: '$greet, ${_displayName()}님.'),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            InkResponse(
              onTap: _openMenu,
              radius: 28,
              child: Semantics(
                label: '메뉴',
                button: true,
                child: _Avatar(name: _displayName(), size: 44),
              ),
            ),
          ],
        ),
        ...lines,
        if (missing > 0 && _selectedDay == null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              DotRow(colors: [c.accent], size: 10, hollow: true),
              const SizedBox(width: 4),
              Text(
                '영수증 없는 내역 $missing건',
                style: TextStyle(color: c.muted, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _monthPill() {
    final c = context.colors;
    final now = DateTime.now();
    final isCurrent = _month.year == now.year && _month.month == now.month;
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: ShapeDecoration(color: c.card, shape: const StadiumBorder()),
      child: Row(
        children: [
          IconButton(
            tooltip: '이전 달',
            onPressed: () => _setMonth(DateTime(_month.year, _month.month - 1)),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Text(
            '${_month.year}년 ${_month.month}월',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          IconButton(
            tooltip: '다음 달',
            onPressed: () => _setMonth(DateTime(_month.year, _month.month + 1)),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
          const Spacer(),
          if (!isCurrent)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: TextButton(
                onPressed: () => _setMonth(now),
                style: TextButton.styleFrom(
                  backgroundColor: c.cardAlt,
                  foregroundColor: Theme.of(context).colorScheme.onSurface,
                ),
                child: const Text('이번 달'),
              ),
            ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(right: 14),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
        ],
      ),
    );
  }

  Widget _filters() {
    final cards = widget.session.cards;
    final scheme = Theme.of(context).colorScheme;
    Widget chip({
      required String label,
      required bool selected,
      required VoidCallback onTap,
      Color? dot,
    }) {
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: FilterChip(
          selected: selected,
          onSelected: (_) => onTap(),
          // avatar 자리를 쓰면 점과 글자 사이가 너무 벌어져서 글자 앞에 직접 붙인다
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dot != null) ...[
                DotRow(colors: [dot], size: 8),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  color: selected ? scheme.surface : scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          chip(
            label: '내 내역',
            selected: _mineOnly,
            onTap: () {
              if (_mineOnly) return;
              setState(() => _mineOnly = true);
              _reload();
            },
          ),
          chip(
            label: '회사 전체',
            selected: !_mineOnly,
            onTap: () {
              if (!_mineOnly) return;
              setState(() => _mineOnly = false);
              _reload();
            },
          ),
          if (cards.length > 1)
            for (final card in cards)
              chip(
                label: card.name,
                dot: _cardColor(card),
                selected: _cardFilter == card.id,
                onTap: () => setState(
                  () => _cardFilter = _cardFilter == card.id ? null : card.id,
                ),
              ),
        ],
      ),
    );
  }

  List<Widget> _listSlivers(List<CardTransaction> visible) {
    final theme = Theme.of(context);
    final c = context.colors;
    if (visible.isEmpty) {
      if (_loading) return const [];
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
            child: Text(
              _error ??
                  (_selectedDay != null
                      ? '${_month.month}월 $_selectedDay일에는 내역이 없어요.'
                      : '오른쪽 아래 버튼으로 영수증을 촬영하세요.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _error != null ? theme.colorScheme.error : c.muted,
              ),
            ),
          ),
        ),
      ];
    }

    // 날짜별 묶음 (서버가 최신순으로 준다)
    final groups = <DateTime, List<CardTransaction>>{};
    for (final t in visible) {
      groups
          .putIfAbsent(
            DateTime(t.usedDate.year, t.usedDate.month, t.usedDate.day),
            () => [],
          )
          .add(t);
    }
    final today = DateTime.now();
    String dayLabel(DateTime d) {
      final diff = DateTime(
        today.year,
        today.month,
        today.day,
      ).difference(d).inDays;
      if (diff == 0) return '오늘';
      if (diff == 1) return '어제';
      return '${d.month}월 ${d.day}일';
    }

    return [
      for (final entry in groups.entries)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverList.list(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                child: Row(
                  children: [
                    Text(
                      dayLabel(entry.key),
                      style: theme.textTheme.titleMedium,
                    ),
                    const Spacer(),
                    Text(
                      '${DateFormat.E('ko_KR').format(entry.key)} · '
                      '${formatWon(entry.value.fold<int>(0, (s, t) => s + t.totalAmount))}',
                      style: TextStyle(color: c.muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              GroupCard(
                child: Column(
                  children: [
                    for (var i = 0; i < entry.value.length; i++) ...[
                      if (i > 0) const Divider(indent: 56, endIndent: 16),
                      _TransactionRow(
                        t: entry.value[i],
                        color: _cardColor(entry.value[i].card),
                        showAuthor: !_mineOnly,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      if (_truncated)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              '내역이 많아 일부만 표시했습니다. 웹에서 전체를 확인하세요.',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.muted),
            ),
          ),
        ),
    ];
  }

  Widget _bottomBar() {
    final c = context.colors;
    final shadow = [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.12),
        blurRadius: 24,
        offset: const Offset(0, 8),
      ),
    ];
    final fg = Theme.of(context).colorScheme.onSurface;
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: ShapeDecoration(
              color: c.card,
              shape: const StadiumBorder(),
              shadows: shadow,
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    onPressed: () => _startCapture(gallery: true),
                    style: TextButton.styleFrom(
                      foregroundColor: fg,
                      minimumSize: const Size.fromHeight(52),
                    ),
                    icon: const Icon(Icons.photo_library_outlined, size: 20),
                    label: const Text('갤러리'),
                  ),
                ),
                Expanded(
                  child: TextButton.icon(
                    onPressed: () => _openReview(null),
                    style: TextButton.styleFrom(
                      foregroundColor: fg,
                      minimumSize: const Size.fromHeight(52),
                    ),
                    icon: const Icon(Icons.edit_note_rounded, size: 22),
                    label: const Text('직접 입력'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Tooltip(
          message: '영수증 촬영',
          child: Material(
            color: c.accent,
            shape: const CircleBorder(),
            elevation: 0,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => _startCapture(gallery: false),
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: shadow,
                ),
                child: Icon(
                  Icons.document_scanner_rounded,
                  color: c.onAccent,
                  size: 28,
                  semanticLabel: '영수증 촬영',
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({
    required this.t,
    required this.color,
    required this.showAuthor,
  });

  final CardTransaction t;
  final Color color;
  final bool showAuthor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hasReceipt = t.receiptUrl != null;
    final sub = [
      t.itemName,
      if (showAuthor && t.author.isNotEmpty) t.author,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        children: [
          // 영수증이 있으면 채운 체크, 없으면 빈 원 (레퍼런스의 완료/할 일 표시)
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: hasReceipt ? color : null,
              border: hasReceipt ? null : Border.all(color: color, width: 2),
            ),
            child: hasReceipt
                ? Icon(Icons.check_rounded, size: 15, color: c.card)
                : null,
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.merchant,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                  ),
                ),
                if (sub.isNotEmpty)
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.muted, fontSize: 13),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatWon(t.totalAmount),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (!hasReceipt)
                Text(
                  '영수증 없음',
                  style: TextStyle(
                    color: c.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.size});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initial = name.isEmpty ? '?' : name.characters.first;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [Brand.navy, Brand.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.4,
        ),
      ),
    );
  }
}

/// 월 달력: 날짜 아래에 그날 쓴 카드 색 점, 오늘은 주황 테두리, 선택한 날은 채운 배경.
class _MonthCalendar extends StatelessWidget {
  const _MonthCalendar({
    required this.month,
    required this.dots,
    required this.selectedDay,
    required this.onTapDay,
  });

  final DateTime month;
  final Map<int, List<Color>> dots;
  final int? selectedDay;
  final ValueChanged<int> onTapDay;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final theme = Theme.of(context);
    final first = DateTime(month.year, month.month);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final lead = first.weekday % 7; // 일요일 시작
    final now = DateTime.now();
    const weekdays = ['일', '월', '화', '수', '목', '금', '토'];
    final cells = lead + daysInMonth;
    final rows = (cells / 7).ceil();

    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Center(
                  child: Text(
                    weekdays[i],
                    style: TextStyle(
                      fontSize: 12,
                      color: i == 0
                          ? Brand.red.withValues(alpha: 0.8)
                          : c.muted,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var r = 0; r < rows; r++)
          Row(
            children: [
              for (var col = 0; col < 7; col++)
                Expanded(
                  child: _cell(
                    context,
                    r * 7 + col - lead + 1,
                    daysInMonth,
                    now,
                    c,
                    theme,
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _cell(
    BuildContext context,
    int day,
    int daysInMonth,
    DateTime now,
    AppColors c,
    ThemeData theme,
  ) {
    if (day < 1 || day > daysInMonth) return const SizedBox(height: 46);
    final isToday =
        now.year == month.year && now.month == month.month && now.day == day;
    final selected = selectedDay == day;
    final isFuture = DateTime(month.year, month.month, day).isAfter(now);
    final dayDots = dots[day] ?? const [];
    return InkResponse(
      onTap: dayDots.isEmpty && !selected ? null : () => onTapDay(day),
      radius: 24,
      child: SizedBox(
        height: 46,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? theme.colorScheme.onSurface : null,
                border: isToday && !selected
                    ? Border.all(color: c.accent, width: 1.8)
                    : null,
              ),
              child: Text(
                '$day',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: dayDots.isNotEmpty || isToday
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: selected
                      ? theme.colorScheme.surface
                      : (isFuture ? c.faint : theme.colorScheme.onSurface),
                ),
              ),
            ),
            const SizedBox(height: 3),
            SizedBox(
              height: 4,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final d in dayDots)
                    Container(
                      width: 8,
                      height: 3.5,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: d,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "새 버전이 있어요" 안내 줄. 누르면 변경 내용과 내려받기, X는 이 버전 알림 끄기.
class _UpdateBanner extends StatelessWidget {
  const _UpdateBanner({
    required this.release,
    required this.onOpen,
    required this.onDismiss,
  });

  final AppRelease release;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.accent.withValues(alpha: 0.14),
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
          child: Row(
            children: [
              Icon(Icons.system_update_rounded, color: c.accent, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '새 버전 ${release.version}이 나왔어요',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                '업데이트',
                style: TextStyle(color: c.accent, fontWeight: FontWeight.w700),
              ),
              IconButton(
                tooltip: '이 버전 알림 끄기',
                onPressed: onDismiss,
                icon: Icon(Icons.close_rounded, size: 18, color: c.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
