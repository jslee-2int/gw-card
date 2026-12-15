import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gw_card/api/api_client.dart';
import 'package:gw_card/api/models.dart';
import 'package:gw_card/auth/session.dart';
import 'package:gw_card/screens/review_screen.dart';
import 'package:gw_card/services/receipt_capture.dart';
import 'package:gw_card/ui/theme.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

// 1x1 투명 PNG (화면 미리보기용)
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class FakeApi extends ApiClient {
  FakeApi() : super(baseUrl: 'http://test');

  ExtractResult? extractResult;
  ApiException? extractError;
  TransactionDraft? created;
  Uint8List? uploaded;

  @override
  Future<ExtractResult> extract(Uint8List jpeg) async {
    if (extractError != null) throw extractError!;
    return extractResult!;
  }

  @override
  Future<CardTransaction> createTransaction(
    TransactionDraft d, {
    Uint8List? receiptJpeg,
    String? filename,
  }) async {
    created = d;
    uploaded = receiptJpeg;
    return CardTransaction.fromJson({
      'id': 1,
      'used_date': isoDateOf(d.usedDate!),
      'merchant': d.merchant,
      'item_name': d.itemName,
      'total_amount': d.totalAmount,
      'supply_value': 0,
      'tax_amount': 0,
      'is_foreign': d.isForeign,
      'usd_amount': d.usdAmount,
      'remarks': d.remarks,
      'card': null,
      'author': '테스터',
      'is_mine': true,
      'receipt_url': null,
    });
  }
}

String isoDateOf(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

void main() {
  late FakeApi api;
  late Session session;

  setUpAll(() => initializeDateFormatting('ko_KR'));

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    api = FakeApi();
    session = Session(api: api)
      ..cards = [
        CorporateCard(id: 1, name: '신한 법인카드1', issuer: '신한카드', last4: '1111'),
        CorporateCard(id: 2, name: '신한 법인카드2', issuer: '신한카드', last4: '2222'),
      ];
  });

  Future<void> pumpReview(
    WidgetTester tester, {
    CapturedReceipt? receipt,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: const Locale('ko', 'KR'),
        supportedLocales: const [Locale('ko', 'KR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<CardTransaction>(
                    builder: (_) =>
                        ReviewScreen(session: session, receipt: receipt),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'fills form from AI result and registers with the receipt image',
    (tester) async {
      api.extractResult = ExtractResult.fromJson({
        'draft': {
          'corporate_card': 2,
          'used_date': '2026-12-15',
          'merchant': '월드에너지스',
          'item_name': '액체질소 165 L',
          'total_amount': 110000,
          'is_foreign': false,
          'usd_amount': null,
          'exchange_rate': null,
          'remarks': '',
        },
        'notes': ['금액 일부가 흐립니다.'],
        'item_suggestions': ['액체질소 165L'],
        'possible_duplicates': [],
      });
      await pumpReview(tester, receipt: CapturedReceipt(_png));

      expect(find.text('월드에너지스'), findsOneWidget);
      expect(find.text('신한 법인카드2 (…2222)'), findsOneWidget);
      expect(find.text('금액 일부가 흐립니다.'), findsOneWidget);
      expect(
        find.textContaining('공급가액 100,000원'),
        findsOneWidget,
      ); // 정수 연산: 1원 오차 없음

      await tester.ensureVisible(find.text('액체질소 165L'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('액체질소 165L')); // 추천 품명 선택
      await tester.pump();
      await tester.tap(find.text('등록'));
      await tester.pumpAndSettle();

      expect(api.created, isNotNull);
      expect(api.created!.cardId, 2);
      expect(api.created!.itemName, '액체질소 165L');
      expect(api.created!.totalAmount, 110000);
      expect(isoDateOf(api.created!.usedDate!), '2026-12-15');
      expect(api.uploaded, _png);
      expect(find.byType(ReviewScreen), findsNothing); // 등록 후 닫힘
    },
  );

  testWidgets('extract failure still allows manual entry', (tester) async {
    api.extractError = ApiException(
      503,
      'ai_busy',
      'AI 요청이 많아 잠시 후 다시 시도해주세요.',
    );
    await pumpReview(tester, receipt: CapturedReceipt(_png));

    expect(find.text('AI 요청이 많아 잠시 후 다시 시도해주세요.'), findsOneWidget);
    expect(find.text('다시 분석'), findsOneWidget);

    await tester.tap(find.text('등록'));
    await tester.pumpAndSettle();
    expect(find.text('거래처를 입력하세요'), findsOneWidget);
    expect(api.created, isNull);

    await tester.enterText(
      find.widgetWithText(TextFormField, '거래처'),
      '드림디포 유성점',
    );
    await tester.enterText(find.widgetWithText(TextFormField, '품명'), '화일철 1개');
    await tester.enterText(
      find.widgetWithText(TextFormField, '합계금액 (원)'),
      '6000',
    );
    await tester.tap(find.text('등록'));
    await tester.pumpAndSettle();
    expect(api.created!.merchant, '드림디포 유성점');
    expect(api.created!.cardId, isNull);
  });

  testWidgets('warns before registering a possible duplicate', (tester) async {
    api.extractResult = ExtractResult.fromJson({
      'draft': {
        'corporate_card': 1,
        'used_date': '2026-12-15',
        'merchant': '카페뮤제오',
        'item_name': '커피원두',
        'total_amount': 29000,
        'is_foreign': false,
        'remarks': '',
      },
      'notes': [],
      'item_suggestions': [],
      'possible_duplicates': [
        {
          'id': 9,
          'used_date': '2026-12-15',
          'merchant': '카페뮤제오',
          'item_name': '커피원두',
          'total_amount': 29000,
          'supply_value': 26363,
          'tax_amount': 2637,
          'is_foreign': false,
          'remarks': '',
          'card': null,
          'author': '홍길동',
          'is_mine': false,
          'receipt_url': null,
        },
      ],
    });
    await pumpReview(tester, receipt: CapturedReceipt(_png));
    expect(find.textContaining('같은 날짜·금액 내역이 이미 있습니다'), findsOneWidget);

    await tester.tap(find.text('등록'));
    await tester.pumpAndSettle();
    expect(find.text('중복 확인'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(api.created, isNull);
  });
}
