import 'package:intl/intl.dart';

final _won = NumberFormat.decimalPattern('ko_KR');

String formatWon(num? value) => value == null ? '-' : '${_won.format(value)}원';

/// 서버와 같은 계산: 공급가액 = int(합계 / 1.1), 세액 = 합계 - 공급가액.
/// 부동소수점 결과까지 서버와 똑같이 맞추려고 같은 방식(double 나눗셈 후 버림)을 쓴다.
(int supply, int tax) splitVat(int total) {
  // total / 1.1 은 부동소수점 오차로 1원 틀림(110000 → 99999) → 정수 연산 (서버와 동일)
  final supply = (total.abs() * 10 ~/ 11) * total.sign;
  return (supply, total - supply);
}

String isoDate(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

String displayDate(DateTime d) =>
    DateFormat('yyyy.MM.dd (E)', 'ko_KR').format(d);

/// "12,300원" 같은 입력에서 숫자만 뽑는다.
int? parseAmount(String text) {
  final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
  return digits.isEmpty ? null : int.tryParse(digits);
}
