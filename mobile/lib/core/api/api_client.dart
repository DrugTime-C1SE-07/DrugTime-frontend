import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'api_exception.dart';

typedef AuthTokenProvider = Future<String?> Function();

/// Gọi khi API trả 401: phiên không còn hiệu lực, app đưa người dùng về màn Đăng nhập.
typedef UnauthorizedHandler = Future<void> Function();

/// Gọi khi API trả 403 với `detail == "account_pending_deletion"`: kích hoạt gate kiểm tra lại.
typedef AccountPendingDeletionHandler = void Function();

/// Lấy access token mới sau khi [failedAccessToken] bị 401; `null` khi phiên đã chết.
/// Lỗi mạng/5xx: ném lỗi (thành [ApiException] tạm thời), không đăng xuất.
typedef SessionRefreshHandler = Future<String?> Function(
    String failedAccessToken);

class ApiClient {
  ApiClient({
    required Uri baseUrl,
    http.Client? httpClient,
    AuthTokenProvider? authTokenProvider,
    UnauthorizedHandler? onUnauthorized,
    AccountPendingDeletionHandler? onAccountPendingDeletion,
    SessionRefreshHandler? sessionRefresher,
    this.timeout = const Duration(seconds: 20),
  })  : _baseUrl = baseUrl,
        _httpClient = httpClient ?? http.Client(),
        _authTokenProvider = authTokenProvider,
        _onUnauthorized = onUnauthorized,
        _onAccountPendingDeletion = onAccountPendingDeletion,
        _sessionRefresher = sessionRefresher;

  final Uri _baseUrl;
  final http.Client _httpClient;
  final AuthTokenProvider? _authTokenProvider;
  final UnauthorizedHandler? _onUnauthorized;
  final AccountPendingDeletionHandler? _onAccountPendingDeletion;
  final SessionRefreshHandler? _sessionRefresher;
  final Duration timeout;

  Future<Object?> getJson(String path, {Map<String, String>? query}) =>
      _send('GET', path, query: query);

  Future<Object?> postJson(String path,
          {required Object? body, String? sessionToken, int? expectedStatus}) =>
      _send('POST', path,
          body: body,
          hasBody: true,
          sessionToken: sessionToken,
          expectedStatus: expectedStatus);

  /// POST không có body và không có `Content-Type`, cho thao tác mà server từ chối mọi body
  /// (kể cả `null` hay `{}`), ví dụ từ chối hoặc hủy liên kết người thân.
  Future<Object?> post(String path, {int? expectedStatus}) =>
      _send('POST', path, expectedStatus: expectedStatus);

  Future<Object?> patchJson(String path, {required Object? body}) =>
      _send('PATCH', path, body: body, hasBody: true);

  Future<Object?> putJson(String path,
          {required Object? body, int? expectedStatus}) =>
      _send('PUT', path,
          body: body, hasBody: true, expectedStatus: expectedStatus);

  // DELETE token gửi JSON body theo contract, khác các route DELETE chỉ có đường dẫn.
  Future<Object?> deleteJson(String path,
          {required Object? body, int? expectedStatus}) =>
      _send('DELETE', path,
          body: body, hasBody: true, expectedStatus: expectedStatus);

  /// Trả `null` với 204 (không có body).
  Future<Object?> delete(String path) => _send('DELETE', path);

  /// Body nhị phân (ví dụ ảnh món qua `GET /meal-images/{id}`, task 5.11). Cùng xác thực,
  /// timeout và cách báo lỗi với các hàm JSON.
  Future<Uint8List> getBytes(String path) async =>
      (await _exchange('GET', path)).bodyBytes;

  /// Trả body JSON đã giải mã, hoặc `null` khi body rỗng (ví dụ 204).
  Future<Object?> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    bool hasBody = false,
    int? expectedStatus,
    String? sessionToken,
  }) async {
    final response = await _exchange(
      method,
      path,
      query: query,
      body: body,
      hasBody: hasBody,
      expectedStatus: expectedStatus,
      sessionToken: sessionToken,
    );
    if (response.bodyBytes.isEmpty) return null;
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  Future<http.Response> _exchange(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    bool hasBody = false,
    int? expectedStatus,
    String? sessionToken,
  }) async {
    var uri = _baseUrl.resolve(path);
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: {...uri.queryParameters, ...query});
    }

    try {
      var token = sessionToken ?? await _authTokenProvider?.call();
      var response = await _sendOnce(method, uri, token, body, hasBody);
      // Token truyền tay (sessionToken) không được refresh: nó thuộc về phiên đã chụp.
      if (response.statusCode == 401 &&
          sessionToken == null &&
          _sessionRefresher != null &&
          token != null &&
          token.isNotEmpty) {
        final fresh = await _refresh(token);
        if (fresh != null) {
          token = fresh;
          response = await _sendOnce(method, uri, token, body, hasBody);
        }
      }

      if (response.statusCode == 401) {
        // A response for an old session must not sign out the new account.
        if (_authTokenProvider == null ||
            await _authTokenProvider.call() == token) {
          await _onUnauthorized?.call();
        }
      } else if (response.statusCode == 403 &&
          _onAccountPendingDeletion != null &&
          _isAccountPendingDeletion(response.body)) {
        // A response for an old session must not lock the new account.
        if (_authTokenProvider == null ||
            await _authTokenProvider.call() == token) {
          _onAccountPendingDeletion.call();
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final headers = {
          for (final entry in response.headers.entries)
            entry.key.toLowerCase(): entry.value
        };
        throw ApiException(
          response.body.isEmpty ? 'Request failed' : response.body,
          statusCode: response.statusCode,
          isTransient: response.statusCode == 408 ||
              response.statusCode == 429 ||
              response.statusCode >= 500,
          retryAfter: _retryAfter(headers['retry-after']),
          remainingOtpAttempts:
              int.tryParse(headers['x-otp-attempts-remaining'] ?? ''),
        );
      }
      // Token PUT/DELETE chỉ được ACK bằng 204; mã 2xx khác vẫn là lệch contract.
      if (expectedStatus != null && response.statusCode != expectedStatus) {
        throw ApiException('Unexpected response status',
            statusCode: response.statusCode);
      }
      return response;
    } on ApiException {
      rethrow;
    } on TimeoutException catch (error) {
      throw ApiException(error.message ?? 'Request timed out',
          isTransient: true);
    } on http.ClientException catch (error) {
      throw ApiException(error.message, isTransient: true);
    }
  }

  Future<http.Response> _sendOnce(String method, Uri uri, String? token,
      Object? body, bool hasBody) async {
    // http.Request chỉ gửi được một lần; lần gửi lại cần request mới.
    final request = http.Request(method, uri);
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    if (hasBody) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    return http.Response.fromStream(
      await _httpClient.send(request).timeout(timeout),
    ).timeout(timeout);
  }

  Future<String?> _refresh(String failedToken) async {
    try {
      return await _sessionRefresher!(failedToken);
    } on ApiException {
      rethrow;
    } on Exception {
      throw const ApiException('Session refresh failed', isTransient: true);
    }
  }

  /// Chỉ nhận dạng số giây nguyên dương; dạng ngày giờ HTTP bị bỏ qua.
  static Duration? _retryAfter(String? header) {
    final seconds = int.tryParse(header?.trim() ?? '');
    return seconds == null || seconds <= 0 ? null : Duration(seconds: seconds);
  }

  static bool _isAccountPendingDeletion(String body) {
    if (body.isEmpty) return false;
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> &&
          decoded['detail'] == 'account_pending_deletion';
    } catch (_) {
      return false;
    }
  }
}
