import 'dart:async';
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

  /// 기기 보안 저장소 응답 대기 한도. 일부 기기(삼성 등)에서 Keystore가 오류를 내거나
  /// 응답하지 않는 경우가 있어, 기다리다 시작 화면에 멈추지 않게 한다.
  static const storageTimeout = Duration(seconds: 5);

  /// 시작할 때 사용자 정보 확인 대기 한도 (AI 분석용 긴 대기시간을 쓰지 않게).
  static const startupProfileTimeout = Duration(seconds: 20);

  /// 앱 시작 시 저장된 로그인 복원. 어떤 경우에도 로딩 상태로 남지 않는다.
  Future<void> restore() async {
    final Map<String, String> saved;
    try {
      saved = await _storage.readAll().timeout(storageTimeout);
    } catch (e) {
      // 저장소를 못 읽음 (Keystore 오류·응답 없음): 다시 로그인하게 하고 손상된 값은 지운다
      debugPrint('secure storage read failed: $e');
      unawaited(_safeStorage(() => _storage.deleteAll()));
      message = '저장된 로그인 정보를 읽지 못했습니다. 다시 로그인해주세요.';
      _set(SessionStatus.loggedOut);
      return;
    }
    final url = saved['server_url'];
    if (url != null && url.isNotEmpty) {
      try {
        api.baseUrl = url;
      } on ApiException {
        // 저장된 주소가 손상됨: 기본 주소를 유지하고 로그인 화면에서 다시 입력받는다
      }
    }
    lastUsername = saved['username'] ?? '';
    final token = saved['token'];
    if (token == null) {
      _set(SessionStatus.loggedOut);
      return;
    }
    api.token = token;
    try {
      await refreshProfile().timeout(startupProfileTimeout);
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
    } catch (e) {
      // 응답이 늦거나 예상 못 한 오류: 일단 진입 (목록은 화면에서 다시 시도)
      debugPrint('startup profile failed: $e');
      _set(SessionStatus.loggedIn);
    }
  }

  /// 저장소 쓰기·지우기. 실패하거나 응답이 없어도 앱 동작은 계속한다
  /// (이 경우 다음 실행 때 자동 로그인만 안 될 뿐).
  Future<void> _safeStorage(Future<void> Function() op) async {
    try {
      await op().timeout(storageTimeout);
    } catch (e) {
      debugPrint('secure storage write failed: $e');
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
    await _safeStorage(
      () => _storage.write(key: 'server_url', value: serverUrl),
    );
  }

  /// 반환값이 null이 아니면 2단계 인증 challenge.
  Future<String?> login(String username, String password) async {
    message = null;
    final res = await api.login(username, password, deviceName: _deviceName());
    await _safeStorage(() => _storage.write(key: 'username', value: username));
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
    await _safeStorage(() => _storage.write(key: 'token', value: res.token));
    await _safeStorage(
      () => _storage.write(key: 'server_url', value: serverUrl),
    );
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
    await _safeStorage(() => _storage.delete(key: 'token'));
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
