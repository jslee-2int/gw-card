// 실제 서버를 대상으로 앱 API 클라이언트 전체 흐름을 확인하는 테스트 (기본 테스트에서는 건너뜀).
//
// flutter test integration/api_e2e_test.dart \
//   --dart-define=GW_URL=http://127.0.0.1:8001 --dart-define=GW_USER=... --dart-define=GW_PASS=... \
//   --dart-define=RECEIPT=C:/path/receipt.jpg
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gw_card/api/api_client.dart';
import 'package:gw_card/api/models.dart';

const url = String.fromEnvironment('GW_URL');
const user = String.fromEnvironment('GW_USER');
const pass = String.fromEnvironment('GW_PASS');
const receipt = String.fromEnvironment('RECEIPT');

void main() {
  final skip = url.isEmpty ? 'GW_URL not set' : null;

  test('login → me → extract → create → list → logout', () async {
    final api = ApiClient(baseUrl: url);

    await expectLater(api.login(user, 'wrong-password'), throwsA(isA<ApiException>()));

    final login = await api.login(user, pass, deviceName: 'e2e test');
    expect(login.needsTwoFactor, isFalse);
    api.token = login.token;

    final (me, cards) = await api.me();
    stdout.writeln('user=${me.name} cards=${cards.map((c) => c.label).join(', ')}');
    expect(cards, isNotEmpty);

    final sw = Stopwatch()..start();
    final result = await api.extract(await File(receipt).readAsBytes());
    final d = result.draft;
    stdout.writeln('extract ${sw.elapsedMilliseconds}ms: date=${d.usedDate} merchant=${d.merchant} item=${d.itemName} '
        'total=${d.totalAmount} card=${d.cardId} notes=${result.notes} suggestions=${result.itemSuggestions} '
        'duplicates=${result.possibleDuplicates.length}');
    expect(d.merchant, isNotEmpty);
    expect(d.totalAmount, isNotNull);

    final created = await api.createTransaction(
      TransactionDraft(
        cardId: d.cardId,
        usedDate: d.usedDate,
        merchant: d.merchant,
        itemName: result.itemSuggestions.isNotEmpty ? result.itemSuggestions.first : d.itemName,
        totalAmount: d.totalAmount,
        remarks: '앱 e2e 테스트',
      ),
      receiptJpeg: await File(receipt).readAsBytes(),
    );
    stdout.writeln('created #${created.id} supply=${created.supplyValue} tax=${created.taxAmount} receipt=${created.receiptUrl}');
    expect(created.isMine, isTrue);
    expect(created.receiptUrl, isNotNull);

    final page = await api.transactions(year: created.usedDate.year, month: created.usedDate.month, mine: true);
    expect(page.results.map((t) => t.id), contains(created.id));

    // 필수값 누락 시 필드별 오류
    try {
      await api.createTransaction(TransactionDraft(merchant: 'x'));
      fail('should fail');
    } on ApiException catch (e) {
      expect(e.fields.keys, containsAll(['used_date', 'item_name', 'total_amount']));
    }

    await api.logout();
    await expectLater(api.me(), throwsA(predicate((e) => e is ApiException && e.isAuthError)));
  }, skip: skip, timeout: const Timeout(Duration(minutes: 2)));
}
