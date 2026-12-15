import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../auth/session.dart';
import '../services/receipt_capture.dart';
import '../ui/theme.dart';
import '../util/format.dart';

/// 영수증 AI 분석 결과를 확인·수정하고 등록하는 화면. [receipt]가 null이면 직접 입력.
/// 등록에 성공하면 만들어진 [CardTransaction]을 돌려주며 닫힌다.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key, required this.session, required this.receipt});

  final Session session;
  final CapturedReceipt? receipt;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  final _formKey = GlobalKey<FormState>();
  final _merchant = TextEditingController();
  final _item = TextEditingController();
  final _total = TextEditingController();
  final _remarks = TextEditingController();
  final _usd = TextEditingController();
  final _rate = TextEditingController();

  int? _cardId;
  DateTime _usedDate = DateTime.now();
  bool _isForeign = false;
  int _formVersion = 0; // AI 결과로 값이 바뀌면 드롭다운을 다시 그리기 위함

  bool _extracting = false;
  String? _extractError;
  List<String> _notes = [];
  List<String> _suggestions = [];
  List<CardTransaction> _duplicates = [];

  bool _submitting = false;
  Map<String, List<String>> _serverErrors = {};

  List<CorporateCard> get _cards => widget.session.cards;

  @override
  void initState() {
    super.initState();
    _total.addListener(() => setState(() {}));
    _merchant.addListener(() => setState(() {}));
    if (widget.receipt != null) _extract();
  }

  @override
  void dispose() {
    for (final c in [_merchant, _item, _total, _remarks, _usd, _rate]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _extract() async {
    setState(() {
      _extracting = true;
      _extractError = null;
    });
    try {
      final res = await widget.session.api.extract(widget.receipt!.jpeg);
      _apply(res);
    } on ApiException catch (e) {
      setState(() {
        _extractError = e.message;
        _notes = e.notes;
      });
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
  }

  void _apply(ExtractResult r) {
    final d = r.draft;
    setState(() {
      _cardId = _cards.any((c) => c.id == d.cardId) ? d.cardId : null;
      if (d.usedDate != null) _usedDate = d.usedDate!;
      _merchant.text = d.merchant;
      _item.text = d.itemName;
      _total.text = d.totalAmount?.toString() ?? '';
      _isForeign = d.isForeign;
      _usd.text = d.usdAmount?.toString() ?? '';
      _rate.text = d.exchangeRate?.toString() ?? '';
      _notes = r.notes;
      _suggestions = r.itemSuggestions.where((s) => s != d.itemName).toList();
      _duplicates = r.possibleDuplicates;
      _formVersion++;
    });
  }

  void _recalcFromUsd() {
    final usd = double.tryParse(_usd.text);
    final rate = double.tryParse(_rate.text);
    if (usd != null && rate != null) {
      _total.text = (usd * rate).round().toString();
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _usedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) setState(() => _usedDate = picked);
  }

  Future<void> _submit() async {
    setState(() => _serverErrors = {});
    if (!_formKey.currentState!.validate()) return;
    if (_duplicates.isNotEmpty) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('중복 확인'),
          content: const Text('같은 날짜·금액의 내역이 이미 있습니다. 그래도 등록할까요?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('등록'),
            ),
          ],
        ),
      );
      if (go != true) return;
    }
    setState(() => _submitting = true);
    try {
      final created = await widget.session.api.createTransaction(
        TransactionDraft(
          cardId: _cardId,
          usedDate: _usedDate,
          merchant: _merchant.text,
          itemName: _item.text,
          totalAmount: parseAmount(_total.text),
          isForeign: _isForeign,
          usdAmount: _isForeign ? double.tryParse(_usd.text) : null,
          exchangeRate: _isForeign ? double.tryParse(_rate.text) : null,
          remarks: _remarks.text,
        ),
        receiptJpeg: widget.receipt?.jpeg,
        filename: '${isoDate(_usedDate)}_receipt.jpg',
      );
      if (mounted) Navigator.of(context).pop(created);
    } on ApiException catch (e) {
      setState(() => _serverErrors = e.fields);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String? _serverError(String field) => _serverErrors[field]?.join(' ');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.colors;
    final total = parseAmount(_total.text);
    final vat = total == null ? null : splitVat(total);
    return Scaffold(
      appBar: AppBar(title: Text(widget.receipt == null ? '직접 입력' : '영수증 확인')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            _headline(theme, total),
            const SizedBox(height: 16),
            if (widget.receipt != null) _receiptPreview(theme),
            if (_extracting) ...[
              const LinearProgressIndicator(
                borderRadius: BorderRadius.all(Radius.circular(4)),
              ),
              const SizedBox(height: 16),
            ],
            if (_extractError != null)
              _Banner(
                color: Brand.red,
                icon: Icons.error_outline_rounded,
                lines: [_extractError!, ..._notes],
                action: TextButton(
                  onPressed: _extract,
                  child: const Text('다시 분석'),
                ),
              ),
            if (_extractError == null && _notes.isNotEmpty)
              _Banner(
                color: Brand.yellow,
                icon: Icons.info_outline_rounded,
                lines: _notes,
              ),
            if (_duplicates.isNotEmpty)
              _Banner(
                color: c.accent,
                icon: Icons.content_copy_rounded,
                lines: [
                  '같은 날짜·금액 내역이 이미 있습니다:',
                  for (final t in _duplicates)
                    '· ${t.merchant} / ${t.itemName} (${t.author})',
                ],
              ),
            AbsorbPointer(
              absorbing: _extracting,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: _extracting ? 0.4 : 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _fields(theme, vat),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: FilledButton(
            onPressed: (_extracting || _submitting) ? null : _submit,
            child: _submitting
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('등록'),
          ),
        ),
      ),
    );
  }

  /// 레퍼런스처럼 흐린 글자 + 진한 값으로 된 큰 문장.
  Widget _headline(ThemeData theme, int? total) {
    final c = context.colors;
    final big = theme.textTheme.headlineSmall!;
    final faint = big.copyWith(color: c.faint);
    if (_extracting) {
      return Text.rich(
        TextSpan(
          style: faint,
          children: [
            TextSpan(text: 'AI가 영수증을\n', style: big),
            const TextSpan(text: '읽고 있어요… (5~10초)'),
          ],
        ),
      );
    }
    final merchant = _merchant.text.trim();
    if (merchant.isEmpty && total == null) {
      return Text.rich(
        TextSpan(
          style: faint,
          children: [
            const TextSpan(text: '어디서 '),
            TextSpan(text: '얼마', style: big),
            const TextSpan(text: '를\n결제했나요?'),
          ],
        ),
      );
    }
    return Text.rich(
      TextSpan(
        style: faint,
        children: [
          if (merchant.isNotEmpty) ...[
            TextSpan(text: merchant, style: big),
            const TextSpan(text: '에서\n'),
          ],
          if (total != null) ...[
            TextSpan(text: formatWon(total), style: big),
            const TextSpan(text: ' 결제했어요.'),
          ],
          if (total == null) const TextSpan(text: '결제한 금액을 입력하세요.'),
        ],
      ),
    );
  }

  List<Widget> _fields(ThemeData theme, (int, int)? vat) {
    const gap = SizedBox(height: 12);
    final c = context.colors;
    Widget title(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
      child: Text(
        t,
        style: TextStyle(
          color: c.muted,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    );
    return [
      GroupCard(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            title('결제'),
            DropdownButtonFormField<int?>(
              key: ValueKey('card-$_formVersion'),
              initialValue: _cardId,
              borderRadius: BorderRadius.circular(16),
              decoration: InputDecoration(
                labelText: '카드',
                errorText: _serverError('corporate_card'),
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('선택 안 함'),
                ),
                for (final card in _cards)
                  DropdownMenuItem<int?>(
                    value: card.id,
                    child: Text(card.label),
                  ),
              ],
              onChanged: (v) => setState(() => _cardId = v),
            ),
            gap,
            InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(14),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: '사용일',
                  suffixIcon: const Icon(
                    Icons.calendar_today_rounded,
                    size: 20,
                  ),
                  errorText: _serverError('used_date'),
                ),
                child: Text(displayDate(_usedDate)),
              ),
            ),
            gap,
            TextFormField(
              controller: _total,
              decoration: InputDecoration(
                labelText: '합계금액 (원)',
                errorText: _serverError('total_amount'),
                helperText: vat == null
                    ? null
                    : '공급가액 ${formatWon(vat.$1)} · 세액 ${formatWon(vat.$2)}',
              ),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (v) =>
                  parseAmount(v ?? '') == null ? '합계금액을 입력하세요' : null,
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      GroupCard(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            title('내용'),
            TextFormField(
              controller: _merchant,
              decoration: InputDecoration(
                labelText: '거래처',
                errorText: _serverError('merchant'),
                counterText: '',
              ),
              maxLength: 100,
              textInputAction: TextInputAction.next,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '거래처를 입력하세요' : null,
            ),
            gap,
            TextFormField(
              controller: _item,
              decoration: InputDecoration(
                labelText: '품명',
                errorText: _serverError('item_name'),
                counterText: '',
              ),
              maxLength: 100,
              textInputAction: TextInputAction.next,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '품명을 입력하세요' : null,
            ),
            gap,
            if (_suggestions.isNotEmpty) ...[
              Text(
                '이 거래처에서 전에 쓴 품명',
                style: TextStyle(color: c.muted, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in _suggestions)
                    ActionChip(
                      label: Text(s),
                      backgroundColor: c.cardAlt,
                      avatar: Icon(
                        Icons.history_rounded,
                        size: 16,
                        color: c.muted,
                      ),
                      onPressed: () => setState(() => _item.text = s),
                    ),
                ],
              ),
              gap,
            ],
            TextFormField(
              controller: _remarks,
              decoration: InputDecoration(
                labelText: '비고 (선택)',
                errorText: _serverError('remarks'),
                counterText: '',
              ),
              maxLength: 200,
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      GroupCard(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: ExpansionTile(
          key: ValueKey('foreign-$_formVersion'),
          initiallyExpanded: _isForeign,
          tilePadding: const EdgeInsets.symmetric(horizontal: 4),
          leading: Icon(Icons.attach_money_rounded, color: c.muted),
          title: const Text('외화(달러) 결제'),
          children: [
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: const Text('달러로 결제했습니다'),
              value: _isForeign,
              onChanged: (v) => setState(() => _isForeign = v),
            ),
            if (_isForeign) ...[
              TextFormField(
                controller: _usd,
                decoration: InputDecoration(
                  labelText: '달러 금액 (\$)',
                  errorText: _serverError('usd_amount'),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => _recalcFromUsd(),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _rate,
                decoration: InputDecoration(
                  labelText: '환율 (KRW/USD)',
                  errorText: _serverError('exchange_rate'),
                  helperText: '입력하면 합계금액이 자동 계산됩니다',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => _recalcFromUsd(),
              ),
              const SizedBox(height: 16),
            ],
          ],
        ),
      ),
    ];
  }

  Widget _receiptPreview(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('영수증')),
              body: InteractiveViewer(
                maxScale: 5,
                child: Center(child: Image.memory(widget.receipt!.jpeg)),
              ),
            ),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Container(
            height: 160,
            color: context.colors.card,
            child: Image.memory(widget.receipt!.jpeg, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.color,
    required this.icon,
    required this.lines,
    this.action,
  });

  final Color color;
  final IconData icon;
  final List<String> lines;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final l in lines) Text(l)],
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}
