import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gw_card/api/api_client.dart';
import 'package:gw_card/auth/session.dart';

/// readAll이 오류를 내거나 응답하지 않는 기기 저장소 (일부 삼성 기기의 Keystore 문제 재현).
class _FakeStorage extends Fake implements FlutterSecureStorage {
  _FakeStorage(this.onReadAll);

  final Future<Map<String, String>> Function() onReadAll;
  bool deleted = false;

  @override
  Future<Map<String, String>> readAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) => onReadAll();

  @override
  Future<void> deleteAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => deleted = true;
}

Session _session(_FakeStorage storage) => Session(
  storage: storage,
  api: ApiClient(baseUrl: 'https://groupware.example.com'),
);

void main() {
  test('저장소가 오류를 내면 로딩에 멈추지 않고 로그인 화면으로', () async {
    final storage = _FakeStorage(
      () async => throw PlatformException(code: 'KeyStoreException'),
    );
    final s = _session(storage);
    await s.restore();
    expect(s.status, SessionStatus.loggedOut);
    expect(s.message, contains('다시 로그인'));
    expect(storage.deleted, isTrue);
  });

  test('저장소가 응답하지 않아도 제한 시간 뒤 로그인 화면으로', () async {
    final s = _session(
      _FakeStorage(() => Completer<Map<String, String>>().future),
    );
    final sw = Stopwatch()..start();
    await s.restore();
    expect(s.status, SessionStatus.loggedOut);
    expect(
      sw.elapsed,
      lessThan(Session.storageTimeout + const Duration(seconds: 2)),
    );
  }, timeout: const Timeout(Duration(seconds: 20)));

  test('저장된 로그인이 없으면 바로 로그인 화면', () async {
    final s = _session(_FakeStorage(() async => {'username': 'hong'}));
    await s.restore();
    expect(s.status, SessionStatus.loggedOut);
    expect(s.lastUsername, 'hong');
    expect(s.message, isNull);
  });
}
