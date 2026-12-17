import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// 새 버전 APK·IPA를 올리는 GitHub 저장소. 앱은 이 저장소의 최신 Release를 보고 업데이트를 알린다.
const updateRepo = 'jslee-2int/gw-card';

/// 자동 확인 간격 (GitHub API는 인증 없이 IP당 시간당 60회라 회사 공용 IP를 고려해 넉넉히).
const _autoCheckInterval = Duration(hours: 12);

class AppRelease {
  AppRelease({
    required this.version,
    required this.tag,
    required this.notes,
    required this.pageUrl,
    this.apkUrl,
    this.ipaUrl,
  });

  final String version; // 1.2.0
  final String tag; // v1.2.0
  final String notes;
  final String pageUrl;
  final String? apkUrl;
  final String? ipaUrl;

  /// 이 기기용 설치 파일이 Release에 붙어 있는지. 없으면 알리지 않는다
  /// (예: Android APK만 먼저 올리고 iOS 빌드는 아직일 때).
  bool hasAssetFor({required bool ios}) =>
      ios ? ipaUrl != null : apkUrl != null;

  /// GitHub `releases/latest` 응답에서.
  factory AppRelease.fromGitHub(Map<String, dynamic> j) {
    final tag = (j['tag_name'] ?? '') as String;
    final assets = ((j['assets'] ?? []) as List).cast<Map<String, dynamic>>();
    List<Map<String, dynamic>> withExt(String ext) => assets
        .where((a) => (a['name'] as String? ?? '').toLowerCase().endsWith(ext))
        .toList();
    final apks = withExt('.apk');
    final ipas = withExt('.ipa');
    // 64비트 휴대폰용(arm64)을 우선
    apks.sort((a, b) => _arm64(b).compareTo(_arm64(a)));
    return AppRelease(
      version: tag.replaceFirst(RegExp(r'^[vV]'), ''),
      tag: tag,
      notes: ((j['body'] ?? '') as String)
          .replaceAll(RegExp(r'[`*]'), '') // 앱에서는 마크다운 기호 없이 보여준다
          .replaceAll('\r\n', '\n')
          .trim(),
      pageUrl:
          (j['html_url'] ?? 'https://github.com/$updateRepo/releases')
              as String,
      apkUrl: apks.isEmpty
          ? null
          : apks.first['browser_download_url'] as String?,
      ipaUrl: ipas.isEmpty
          ? null
          : ipas.first['browser_download_url'] as String?,
    );
  }

  static int _arm64(Map<String, dynamic> a) =>
      (a['name'] as String).contains('arm64') ? 1 : 0;
}

/// 버전 비교 (1.10.0 > 1.9.2). `+빌드번호`와 `-접미사`는 무시. a가 크면 양수.
int compareVersions(String a, String b) {
  List<int> parts(String v) => v
      .split(RegExp(r'[+-]'))
      .first
      .split('.')
      .map((p) => int.tryParse(p.trim()) ?? 0)
      .toList();
  final pa = parts(a), pb = parts(b);
  for (var i = 0; i < 3; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x - y;
  }
  return 0;
}

class UpdateChecker {
  UpdateChecker({
    Dio? dio,
    FlutterSecureStorage? storage,
    Future<String> Function()? currentVersion,
    bool? ios,
  }) : ios = ios ?? Platform.isIOS,
       _dio = dio ?? Dio(),
       _storage = storage ?? const FlutterSecureStorage(),
       _currentVersion =
           currentVersion ??
           (() async => (await PackageInfo.fromPlatform()).version);

  final bool ios;
  final Dio _dio;
  final FlutterSecureStorage _storage;
  final Future<String> Function() _currentVersion;

  static const _checkedAtKey = 'update_checked_at';
  static const _dismissedKey = 'update_dismissed_tag';

  Future<String> currentVersion() => _currentVersion();

  Future<AppRelease> latest() async {
    final res = await _dio.get<Map<String, dynamic>>(
      'https://api.github.com/repos/$updateRepo/releases/latest',
      options: Options(
        headers: {'Accept': 'application/vnd.github+json'},
        receiveTimeout: const Duration(seconds: 10),
        sendTimeout: const Duration(seconds: 10),
      ),
    );
    return AppRelease.fromGitHub(res.data!);
  }

  /// 지금 버전보다 새 Release가 있으면 돌려준다.
  /// [manual]이 false면 12시간에 한 번만 묻고, '나중에'로 넘긴 버전은 다시 알리지 않는다.
  /// 네트워크 오류 등은 [manual]일 때만 예외로 올린다.
  Future<AppRelease?> check({bool manual = false}) async {
    try {
      if (!manual) {
        final last = DateTime.tryParse(await _read(_checkedAtKey) ?? '');
        if (last != null &&
            DateTime.now().difference(last) < _autoCheckInterval) {
          return null;
        }
      }
      final release = await latest();
      final isNew =
          compareVersions(release.version, await _currentVersion()) > 0 &&
          release.hasAssetFor(ios: ios);
      final dismissed = !manual && await _read(_dismissedKey) == release.tag;
      if (!isNew || dismissed) {
        // 알릴 게 없을 때만 간격을 둔다. 새 버전이 있으면 업데이트할 때까지 매번 알린다.
        await _write(_checkedAtKey, DateTime.now().toIso8601String());
        return null;
      }
      return release;
    } catch (_) {
      if (manual) rethrow;
      return null;
    }
  }

  Future<void> dismiss(AppRelease r) => _write(_dismissedKey, r.tag);

  // 기기 보안 저장소가 응답하지 않아도 업데이트 확인이 멈추지 않게 (읽기 실패 = 기록 없음)
  static const _storageTimeout = Duration(seconds: 5);

  Future<String?> _read(String key) async {
    try {
      return await _storage.read(key: key).timeout(_storageTimeout);
    } catch (_) {
      return null;
    }
  }

  Future<void> _write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value).timeout(_storageTimeout);
    } catch (_) {}
  }
}
