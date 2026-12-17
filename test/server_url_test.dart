import 'package:flutter_test/flutter_test.dart';
import 'package:gw_card/api/api_client.dart';

/// 공개 빌드는 서버 주소 없이 배포된다 (로그인 화면에서 입력).
/// 주소가 비었거나 잘못되어도 앱이 시작 단계에서 죽으면 안 된다.
void main() {
  test('서버 주소가 비어 있어도 ApiClient를 만들 수 있다', () {
    final api = ApiClient(baseUrl: '');
    expect(api.baseUrl, '');
  });

  test('주소만 입력하면 https와 /api/v1을 붙인다', () {
    final api = ApiClient(baseUrl: 'example.com/');
    expect(api.baseUrl, 'https://example.com/api/v1');
    expect(api.absoluteUrl('/media/a.jpg'), 'https://example.com/media/a.jpg');
  });

  test('잘못된 주소는 ApiException으로 알려준다', () {
    final api = ApiClient(baseUrl: '');
    expect(() => api.baseUrl = 'https:///api', throwsA(isA<ApiException>()));
    expect(api.baseUrl, '');
  });
}
