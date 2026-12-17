import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../util/format.dart';
import 'models.dart';

/// 서버가 돌려준 오류 ({"ok": false, "error": {"code", "message"}, "fields": {...}}).
class ApiException implements Exception {
  final int status;
  final String code;
  final String message;
  final Map<String, List<String>> fields;
  final List<String> notes;

  ApiException(
    this.status,
    this.code,
    this.message, {
    this.fields = const {},
    this.notes = const [],
  });

  bool get isAuthError => status == 401;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({
    required String baseUrl,
    this.token,
    Dio? dio,
    this.onUnauthorized,
  }) : _dio = dio ?? Dio() {
    this.baseUrl = baseUrl;
    _dio.options
      ..connectTimeout = const Duration(seconds: 15)
      ..sendTimeout = const Duration(seconds: 60)
      ..receiveTimeout =
          const Duration(seconds: 120) // AI 분석은 수 초~수십 초
      ..validateStatus = (_) => true;
  }

  final Dio _dio;
  String? token;

  /// 저장된 토큰이 만료·폐기되어 401을 받으면 호출 (로그인 화면으로 보내기 위함).
  void Function()? onUnauthorized;

  String get baseUrl => _dio.options.baseUrl;

  set baseUrl(String value) {
    var url = value.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    // 공개 빌드는 서버 주소 없이 시작한다 (로그인 화면에서 입력받음)
    if (url.isEmpty) {
      _dio.options.baseUrl = '';
      return;
    }
    // 'example.com'처럼 주소만 입력하면 https로
    if (!url.contains('://')) url = 'https://$url';
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) {
      throw ApiException(
        0,
        'invalid_server',
        '서버 주소가 올바르지 않습니다. 예: https://example.com',
      );
    }
    _dio.options.baseUrl = '$url/api/v1';
  }

  /// 영수증 이미지처럼 서버 루트 기준 경로(/media/...)를 절대 URL로.
  String absoluteUrl(String path) =>
      baseUrl.replaceFirst(RegExp(r'/api/v1$'), '') + path;

  Options get _auth =>
      Options(headers: {if (token != null) 'Authorization': 'Bearer $token'});

  Future<Map<String, dynamic>> _send(Future<Response<dynamic>> request) async {
    final Response<dynamic> res;
    try {
      res = await request;
    } on DioException catch (e) {
      // 주소 오타 → DNS 조회 실패. 인터넷 문제가 아니라 주소 문제임을 알려준다.
      if ('${e.error}'.contains('Failed host lookup')) {
        final host = Uri.tryParse(baseUrl)?.host ?? baseUrl;
        throw ApiException(
          0,
          'host_not_found',
          '서버 주소($host)를 찾을 수 없습니다. 서버 설정의 주소를 확인하세요.',
        );
      }
      final msg = switch (e.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout => '서버 응답이 늦습니다. 잠시 후 다시 시도해주세요.',
        _ => '서버에 연결할 수 없습니다. 인터넷 연결을 확인해주세요.',
      };
      throw ApiException(0, 'network', msg);
    }
    final body = res.data;
    if (body is! Map<String, dynamic>) {
      // JSON이 아닌 404 = 앱 API가 없는 서버이거나 주소가 틀림
      if (res.statusCode == 404) {
        throw ApiException(
          404,
          'api_not_found',
          '이 서버에서 앱 기능을 찾을 수 없습니다. 서버 주소를 확인하세요.',
        );
      }
      throw ApiException(
        res.statusCode ?? 0,
        'bad_response',
        '서버 응답을 해석하지 못했습니다. (${res.statusCode})',
      );
    }
    if (body['ok'] == true) return body;

    final err = (body['error'] as Map?) ?? const {};
    final fields = <String, List<String>>{};
    (body['fields'] as Map?)?.forEach(
      (k, v) => fields[k as String] = (v as List).map((e) => '$e').toList(),
    );
    final ex = ApiException(
      res.statusCode ?? 0,
      (err['code'] ?? 'error') as String,
      (err['message'] ?? '요청을 처리하지 못했습니다.') as String,
      fields: fields,
      notes: ((body['notes'] ?? []) as List).map((e) => '$e').toList(),
    );
    if (ex.isAuthError && token != null) onUnauthorized?.call();
    throw ex;
  }

  // ------------------------------------------------------------------ auth

  Future<LoginResult> login(
    String username,
    String password, {
    String deviceName = '',
  }) async {
    final body = await _send(
      _dio.post(
        '/auth/login/',
        data: {
          'username': username,
          'password': password,
          'device_name': deviceName,
        },
      ),
    );
    if (body['two_factor_required'] == true) {
      return LoginResult(challenge: body['challenge'] as String);
    }
    return LoginResult(
      token: body['token'] as String,
      user: AppUser.fromJson(body['user'] as Map<String, dynamic>),
    );
  }

  Future<LoginResult> verifyTwoFactor(String challenge, String code) async {
    final body = await _send(
      _dio.post('/auth/2fa/', data: {'challenge': challenge, 'code': code}),
    );
    return LoginResult(
      token: body['token'] as String,
      user: AppUser.fromJson(body['user'] as Map<String, dynamic>),
    );
  }

  Future<void> logout() async {
    await _send(_dio.post('/auth/logout/', options: _auth));
  }

  Future<(AppUser, List<CorporateCard>)> me() async {
    final body = await _send(_dio.get('/me/', options: _auth));
    final cards = (body['cards'] as List)
        .map((e) => CorporateCard.fromJson(e as Map<String, dynamic>))
        .toList();
    return (AppUser.fromJson(body['user'] as Map<String, dynamic>), cards);
  }

  // ------------------------------------------------------------------ card

  Future<ExtractResult> extract(Uint8List jpeg) async {
    final form = FormData.fromMap({
      'receipt': MultipartFile.fromBytes(
        jpeg,
        filename: 'receipt.jpg',
        contentType: DioMediaType('image', 'jpeg'),
      ),
    });
    final body = await _send(
      _dio.post('/card/extract/', data: form, options: _auth),
    );
    return ExtractResult.fromJson(body);
  }

  Future<TransactionPage> transactions({
    int? year,
    int? month,
    bool mine = false,
    int page = 1,
  }) async {
    final body = await _send(
      _dio.get(
        '/card/transactions/',
        options: _auth,
        queryParameters: {
          'year': ?year,
          'month': ?month,
          if (mine) 'mine': 1,
          'page': page,
        },
      ),
    );
    return TransactionPage.fromJson(body);
  }

  Future<CardTransaction> createTransaction(
    TransactionDraft d, {
    Uint8List? receiptJpeg,
    String? filename,
  }) async {
    final map = <String, dynamic>{
      if (d.cardId != null) 'corporate_card': d.cardId,
      if (d.usedDate != null) 'used_date': isoDate(d.usedDate!),
      'merchant': d.merchant.trim(),
      'item_name': d.itemName.trim(),
      if (d.totalAmount != null) 'total_amount': d.totalAmount,
      if (d.isForeign) 'is_foreign': 'on',
      if (d.isForeign && d.usdAmount != null) 'usd_amount': d.usdAmount,
      if (d.isForeign && d.exchangeRate != null)
        'exchange_rate': d.exchangeRate,
      'remarks': d.remarks.trim(),
      if (receiptJpeg != null)
        'receipt': MultipartFile.fromBytes(
          receiptJpeg,
          filename: filename ?? 'receipt.jpg',
          contentType: DioMediaType('image', 'jpeg'),
        ),
    };
    final body = await _send(
      _dio.post(
        '/card/transactions/',
        data: FormData.fromMap(map),
        options: _auth,
      ),
    );
    return CardTransaction.fromJson(
      body['transaction'] as Map<String, dynamic>,
    );
  }
}
