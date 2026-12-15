import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../services/receipt_capture.dart';

/// 데모 모드: 서버 없이 가짜 데이터로 화면을 보여준다 (README 스크린샷용).
/// `flutter run --dart-define=GW_DEMO=true` 로만 켜진다.
const demoMode = bool.fromEnvironment('GW_DEMO');

final _cards = [
  CorporateCard(id: 1, name: '법인카드1', issuer: '카드사', last4: '1111'),
  CorporateCard(id: 2, name: '법인카드2', issuer: '카드사', last4: '2222'),
];

final _me = AppUser(id: 1, username: 'demo', name: '홍길동');

class DemoApi extends ApiClient {
  DemoApi() : super(baseUrl: _demoServer);

  static const _demoServer = 'https://groupware.example.com';

  /// 기기에 저장된 실제 서버 주소가 화면에 나오지 않게 항상 예시 주소를 쓴다.
  @override
  set baseUrl(String value) => super.baseUrl = _demoServer;

  late final List<CardTransaction> _items = _seed();
  int _nextId = 100;

  static List<CardTransaction> _seed() {
    final now = DateTime.now();
    DateTime day(int d) => DateTime(now.year, now.month, d.clamp(1, now.day));
    CardTransaction t(
      int id,
      int d,
      String merchant,
      String item,
      int total, {
      int card = 1,
      String author = '홍길동',
      bool receipt = true,
    }) {
      final supply = total * 10 ~/ 11;
      return CardTransaction(
        id: id,
        usedDate: day(d),
        merchant: merchant,
        itemName: item,
        totalAmount: total,
        supplyValue: supply,
        taxAmount: total - supply,
        isForeign: false,
        usdAmount: null,
        remarks: '',
        card: _cards[card - 1],
        author: author,
        isMine: author == '홍길동',
        receiptUrl: receipt ? '/media/demo.jpg' : null,
      );
    }

    return [
      t(1, now.day, '오피스디포 대전점', '복사용지 A4 1박스', 32000),
      t(2, now.day - 2, '카페 브라운', '회의 다과', 18500, card: 2),
      t(3, now.day - 2, '스마트주차장', '외근 주차비', 6000, receipt: false),
      t(4, now.day - 5, '다이소 둔산점', '케이블 타이, 수납함', 9000),
      t(5, now.day - 8, '한빛가스', '액체질소 165L', 132000, card: 2),
      t(6, now.day - 11, '클라우드호스팅', '홈페이지 호스팅 비용', 11000, receipt: false),
      t(7, now.day - 3, '문구나라', '볼펜 2개', 4000, author: '김민준'),
      t(8, now.day - 6, '한식당 소담', '팀 점심', 54000, card: 2, author: '박서연'),
    ]..sort((a, b) => b.usedDate.compareTo(a.usedDate));
  }

  @override
  Future<LoginResult> login(
    String username,
    String password, {
    String deviceName = '',
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    return LoginResult(token: 'demo', user: _me);
  }

  @override
  Future<LoginResult> verifyTwoFactor(String challenge, String code) async =>
      LoginResult(token: 'demo', user: _me);

  @override
  Future<void> logout() async {}

  @override
  Future<(AppUser, List<CorporateCard>)> me() async => (_me, _cards);

  @override
  Future<ExtractResult> extract(Uint8List jpeg) async {
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    final now = DateTime.now();
    return ExtractResult(
      draft: TransactionDraft(
        cardId: 1,
        usedDate: DateTime(now.year, now.month, now.day),
        merchant: '오피스디포 대전점',
        itemName: '복사용지 A4 2박스',
        totalAmount: 48000,
      ),
      notes: const [],
      itemSuggestions: const ['복사용지 A4 1박스', '토너 카트리지'],
      possibleDuplicates: const [],
    );
  }

  @override
  Future<TransactionPage> transactions({
    int? year,
    int? month,
    bool mine = false,
    int page = 1,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final list = _items
        .where(
          (t) =>
              (year == null || t.usedDate.year == year) &&
              (month == null || t.usedDate.month == month),
        )
        .where((t) => !mine || t.isMine)
        .toList();
    return TransactionPage(
      results: list,
      page: 1,
      numPages: 1,
      count: list.length,
    );
  }

  @override
  Future<CardTransaction> createTransaction(
    TransactionDraft d, {
    Uint8List? receiptJpeg,
    String? filename,
  }) async {
    final total = d.totalAmount ?? 0;
    final supply = total * 10 ~/ 11;
    final created = CardTransaction(
      id: _nextId++,
      usedDate: d.usedDate ?? DateTime.now(),
      merchant: d.merchant,
      itemName: d.itemName,
      totalAmount: total,
      supplyValue: supply,
      taxAmount: total - supply,
      isForeign: d.isForeign,
      usdAmount: d.usdAmount,
      remarks: d.remarks,
      card: _cards.where((c) => c.id == d.cardId).firstOrNull,
      author: '홍길동',
      isMine: true,
      receiptUrl: receiptJpeg == null ? null : '/media/demo.jpg',
    );
    _items.insert(0, created);
    return created;
  }
}

/// 카메라 대신 그려 만든 예시 영수증 이미지를 돌려준다.
class DemoCapture extends ReceiptCapture {
  @override
  Future<CapturedReceipt?> scan() async => CapturedReceipt(await _receipt());

  @override
  Future<CapturedReceipt?> pickFromGallery() => scan();

  static Future<Uint8List> _receipt() async {
    const w = 600.0, h = 820.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, w, h),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    var y = 40.0;
    void line(
      String text, {
      double size = 22,
      bool bold = false,
      TextAlign align = TextAlign.left,
    }) {
      final pb =
          ui.ParagraphBuilder(
              ui.ParagraphStyle(textAlign: align, fontSize: size),
            )
            ..pushStyle(
              ui.TextStyle(
                color: const Color(0xFF222222),
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              ),
            )
            ..addText(text);
      final p = pb.build()
        ..layout(const ui.ParagraphConstraints(width: w - 80));
      canvas.drawParagraph(p, Offset(40, y));
      y += p.height + 10;
    }

    final now = DateTime.now();
    final date =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} 14:32';
    line('오피스디포 대전점', size: 34, bold: true, align: TextAlign.center);
    line('사업자 123-45-67890', size: 20, align: TextAlign.center);
    line('--------------------------------------------', size: 18);
    line('일시  $date');
    line('--------------------------------------------', size: 18);
    line('복사용지 A4 (2,500매)   2   48,000');
    line('--------------------------------------------', size: 18);
    line('공급가액                     43,636');
    line('부가세                          4,364');
    line('합계                         48,000', size: 28, bold: true);
    line('--------------------------------------------', size: 18);
    line('신용카드  ****-****-****-1111');
    line('승인번호 12345678   일시불');
    final image = await recorder.endRecording().toImage(w.toInt(), h.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }
}
