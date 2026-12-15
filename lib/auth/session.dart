import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/api_client.dart';
import '../api/models.dart';

/// 기본 서버 주소. 소스에 넣지 않고 빌드할 때 주입한다:
/// `flutter build apk --dart-define-from-file=config/server.json` (config/server.example.json 참고).
/// 비어 있으면 로그인 화면의 '서버 설정'에서 입력한다.
const defaultServerUrl = String.fromEnvironment('GW_SERVER_URL');

/// 서버 주소 입력 예시 (화면 안내용).
const exampleServerUrl = 'https://groupware.example.com';

enum SessionStatus { loading, loggedOut, loggedIn }

/// 로그인 상태와 API 클라이언트를 보관. 토큰은 기기 보안 저장소(Android Keystore)에만 저장하고
/// 비밀번호는 저장하지 않는다. 토큰은 마지막 사용 후 30일간 유효(서버에서 사용할 때마다 연장).
class Session extends ChangeNotifier {
  Session({FlutterSecureStorage? storage, ApiClient? api})
    : _storage = storage ?? const FlutterSecureStorage(),
      api = api ?? ApiClient(baseUrl: defaultServerUrl) {
    this.api.onUnauthorized = _onUnauthorized;
  }

  final FlutterSecureStorage _storage;
  final ApiClient api;

  SessionStatus status = SessionStatus.loading;
  AppUser? user;
  List<CorporateCard> cards = [];
  String lastUsername = '';
  String? message; // 로그인 화면에 보여줄 안내 (예: 세션 만료)

  String get serverUrl => api.baseUrl.replaceFirst(RegExp(r'/api/v1$'), '');

  Future<void> restore() async {
    final url = await _storage.read(key: 'server_url');
    if (url != null && url.isNotEmpty) api.baseUrl = url;
    lastUsername = await _storage.read(key: 'username') ?? '';
    final token = await _storage.read(key: 'token');
    if (token == null) {
      _set(SessionStatus.loggedOut);
      return;
    }
    api.token = token;
    try {
      await refreshProfile();
      _set(SessionStatus.loggedIn);
    } on ApiException catch (e) {
      if (e.isAuthError || e.status == 403) {
        await _clearToken();
        message = e.message;
        _set(SessionStatus.loggedOut);
      } else {
        // 오프라인 등: 토큰은 유지하고 일단 진입 (목록은 화면에서 다시 시도)
        _set(SessionStatus.loggedIn);
      }
    }
  }

  Future<void> refreshProfile() async {
    final (u, c) = await api.me();
    user = u;
    cards = c;
    notifyListeners();
  }

  Future<void> setServerUrl(String url) async {
    api.baseUrl = url;
    await _storage.write(key: 'server_url', value: serverUrl);
  }

  /// 반환값이 null이 아니면 2단계 인증 challenge.
  Future<String?> login(String username, String password) async {
    message = null;
    final res = await api.login(username, password, deviceName: _deviceName());
    await _storage.write(key: 'username', value: username);
    lastUsername = username;
    if (res.needsTwoFactor) return res.challenge;
    await _completeLogin(res);
    return null;
  }

  Future<void> verifyTwoFactor(String challenge, String code) async {
    final res = await api.verifyTwoFactor(challenge, code);
    await _completeLogin(res);
  }

  Future<void> logout() async {
    try {
      await api.logout();
    } on ApiException {
      // 이미 만료된 토큰이어도 기기에서는 지운다
    }
    await _clearToken();
    user = null;
    _set(SessionStatus.loggedOut);
  }

  Future<void> _completeLogin(LoginResult res) async {
    api.token = res.token;
    await _storage.write(key: 'token', value: res.token);
    await _storage.write(key: 'server_url', value: serverUrl);
    user = res.user;
    try {
      await refreshProfile();
    } on ApiException {
      // 카드 목록은 나중에 다시 불러온다
    }
    _set(SessionStatus.loggedIn);
  }

  void _onUnauthorized() {
    _clearToken();
    message = '로그인이 만료되었습니다. 다시 로그인해주세요.';
    _set(SessionStatus.loggedOut);
  }

  Future<void> _clearToken() async {
    api.token = null;
    await _storage.delete(key: 'token');
  }

  void _set(SessionStatus s) {
    status = s;
    notifyListeners();
  }

  String _deviceName() {
    if (kIsWeb) return 'web';
    return '${Platform.operatingSystem} app';
  }
}
