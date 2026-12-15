import 'package:flutter_test/flutter_test.dart';
import 'package:gw_card/services/update_checker.dart';

void main() {
  test('버전 비교', () {
    expect(compareVersions('1.0.1', '1.0.0'), greaterThan(0));
    expect(compareVersions('1.10.0', '1.9.9'), greaterThan(0));
    expect(compareVersions('1.0', '1.0.0'), 0);
    expect(compareVersions('1.0.0+3', '1.0.0'), 0);
    expect(compareVersions('0.9.0', '1.0.0'), lessThan(0));
  });

  test('GitHub Release 응답에서 arm64 APK를 고른다', () {
    final r = AppRelease.fromGitHub({
      'tag_name': 'v1.2.0',
      'body': '**변경** `내용`\r\n',
      'html_url': 'https://github.com/x/y/releases/tag/v1.2.0',
      'assets': [
        {'name': 'notes.txt', 'browser_download_url': 'https://d/notes.txt'},
        {
          'name': 'gw-card-1.2.0-armv7.apk',
          'browser_download_url': 'https://d/v7.apk',
        },
        {
          'name': 'gw-card-1.2.0-arm64.apk',
          'browser_download_url': 'https://d/arm64.apk',
        },
        {
          'name': 'gw-card-1.2.0-unsigned.ipa',
          'browser_download_url': 'https://d/app.ipa',
        },
      ],
    });
    expect(r.version, '1.2.0');
    expect(r.notes, '변경 내용');
    expect(r.apkUrl, 'https://d/arm64.apk');
    expect(r.ipaUrl, 'https://d/app.ipa');
    expect(r.hasAssetFor(ios: true), isTrue);
  });

  test('APK가 없으면 apkUrl은 null', () {
    final r = AppRelease.fromGitHub({'tag_name': '2.0.0', 'assets': []});
    expect(r.version, '2.0.0');
    expect(r.apkUrl, isNull);
    expect(r.hasAssetFor(ios: false), isFalse);
    expect(r.hasAssetFor(ios: true), isFalse);
  });
}
