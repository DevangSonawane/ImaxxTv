import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../auth/token_store.dart';

/// Staging API. Override with `--dart-define=API_BASE_URL=...` for other environments.
const apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://imaxx-api-746079734000.asia-south1.run.app/api/v1',
);

/// Error from the API envelope `{ success: false, error: { code, message, details } }`.
/// Branch on [code], never on [message].
class ApiException implements Exception {
  ApiException(this.code, this.message, {this.status = 0, this.details});
  final String code;
  final String message;
  final int status;
  final Map<String, dynamic>? details;

  /// `details.attemptsLeft` on OTP_INVALID / PIN_INVALID.
  int? get attemptsLeft => (details?['attemptsLeft'] as num?)?.toInt();

  /// Seconds to wait, on any `429` (RATE_LIMITED, OTP_COOLDOWN, TOO_MANY_*).
  int? get retryAfter => (details?['retryAfter'] as num?)?.toInt();

  /// Field errors from VALIDATION_ERROR, keyed by path.
  Map<String, String> get fieldErrors {
    final issues = details?['issues'];
    if (issues is! List) return const {};
    final out = <String, String>{};
    for (final i in issues.whereType<Map>()) {
      out.putIfAbsent('${i['path']}', () => '${i['message']}');
    }
    return out;
  }

  static const network = 'NETWORK_ERROR';

  /// The service is paused (`503 MAINTENANCE`), not the account's fault.
  bool get isMaintenance => code == 'MAINTENANCE';

  /// Nothing wrong with the request: offline, server trouble or rate limit. Try later.
  bool get isTemporary => code == network || status >= 500 || status == 429;

  @override
  String toString() => 'ApiException($status $code: $message)';
}

/// Codes that mean the session is gone and the user must log in again.
const _sessionDeadCodes = {
  'UNAUTHORIZED',
  'INVALID_TOKEN',
  'SESSION_REVOKED',
  'REFRESH_TOKEN_EXPIRED',
  'INVALID_REFRESH_TOKEN',
};

/// JSON client for the IMAXX API: unwraps the envelope, attaches the access token,
/// and on `401 TOKEN_EXPIRED` refreshes once (single-flight) and retries.
class ApiClient {
  ApiClient(this._tokens, {http.Client? client}) : _http = client ?? http.Client();

  final TokenStore _tokens;
  final http.Client _http;

  /// Called when the session can't be recovered (revoked / refresh expired).
  void Function()? onSessionExpired;

  /// `503 MAINTENANCE` from any call, with the message to show full screen.
  void Function(String message)? onMaintenance;

  /// `403 ACCOUNT_BLOCKED` from a signed-in call: sign out and say why.
  void Function()? onAccountBlocked;

  Future<String?>? _refreshing;

  Future<dynamic> get(String path, {bool auth = true, Map<String, String>? headers}) =>
      _send('GET', path, auth: auth, headers: headers);
  Future<dynamic> post(String path, {Object? body, bool auth = false, Map<String, String>? headers}) =>
      _send('POST', path, body: body, auth: auth, headers: headers);
  Future<dynamic> put(String path, {Object? body, bool auth = true, Map<String, String>? headers}) =>
      _send('PUT', path, body: body, auth: auth, headers: headers);
  Future<dynamic> patch(String path, {Object? body, bool auth = true}) => _send('PATCH', path, body: body, auth: auth);
  Future<dynamic> delete(String path, {bool auth = true, Map<String, String>? headers}) =>
      _send('DELETE', path, auth: auth, headers: headers);

  /// A file answer (invoice PDF). Errors still come in the JSON envelope.
  Future<Uint8List> getBytes(String path) async => await _send('GET', path, auth: true, bytes: true) as Uint8List;

  Future<dynamic> _send(
    String method,
    String path, {
    Object? body,
    bool auth = false,
    Map<String, String>? headers,
    bool retried = false,
    bool bytes = false,
  }) async {
    final h = <String, String>{'Accept': bytes ? '*/*' : 'application/json', ...?headers};
    if (body != null) h['Content-Type'] = 'application/json';
    if (auth) {
      final token = await _tokens.accessToken();
      if (token != null) h['Authorization'] = 'Bearer $token';
    }

    final req = http.Request(method, Uri.parse('$apiBaseUrl$path'))..headers.addAll(h);
    if (body != null) req.body = jsonEncode(body);

    http.Response res;
    try {
      res = await http.Response.fromStream(await _http.send(req).timeout(const Duration(seconds: 20)));
    } on TimeoutException {
      throw ApiException(ApiException.network, 'The server took too long to respond. Try again.');
    } on SocketException {
      throw ApiException(ApiException.network, 'No internet connection.');
    } on http.ClientException {
      throw ApiException(ApiException.network, 'Could not reach IMAXX TV. Check your connection.');
    }

    final isJson = (res.headers['content-type'] ?? '').contains('json');
    if (bytes && res.statusCode == 200 && !isJson) return res.bodyBytes;

    Map<String, dynamic>? json;
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is Map<String, dynamic>) json = decoded;
    } catch (_) {}

    if (!bytes && json != null && json['success'] == true) return json['data'];

    final err = json?['error'] as Map<String, dynamic>?;
    final e = ApiException(
      (err?['code'] as String?) ?? 'INTERNAL_ERROR',
      (err?['message'] as String?) ?? 'Something went wrong. Please try again.',
      status: res.statusCode,
      details: err?['details'] as Map<String, dynamic>?,
    );
    if (e.isMaintenance) onMaintenance?.call(e.message);
    if (auth && e.code == 'ACCOUNT_BLOCKED') onAccountBlocked?.call();
    if (e.status == 429) {
      final ra = int.tryParse(res.headers['retry-after'] ?? '');
      if (ra != null && e.retryAfter == null) {
        throw ApiException(e.code, e.message, status: e.status, details: {...?e.details, 'retryAfter': ra});
      }
    }

    if (auth && res.statusCode == 401) {
      if (e.code == 'TOKEN_EXPIRED' && !retried) {
        final fresh = await refresh();
        if (fresh != null) {
          return _send(method, path, body: body, auth: auth, headers: headers, retried: true, bytes: bytes);
        }
        onSessionExpired?.call();
      } else if (_sessionDeadCodes.contains(e.code)) {
        onSessionExpired?.call();
      }
    }
    throw e;
  }

  /// Exchanges the refresh token for a new pair. Concurrent callers share one request,
  /// since refresh tokens are single-use. Returns the new access token, or null if the
  /// session is dead.
  Future<String?> refresh() => _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<String?> _doRefresh() async {
    final rt = await _tokens.refreshToken();
    if (rt == null) return null;
    try {
      final data = await _send('POST', '/auth/refresh', body: {'refreshToken': rt}) as Map<String, dynamic>;
      await _tokens.save(data);
      return data['accessToken'] as String?;
    } on ApiException catch (e) {
      // Another refresh (e.g. a previous app run) already rotated it: use what's stored now.
      if (e.code == 'REFRESH_TOKEN_USED') {
        final now = await _tokens.refreshToken();
        if (now != null && now != rt) return _tokens.accessToken();
      }
      // Maintenance or a bad connection must not sign anyone out.
      if (e.isTemporary) rethrow;
      return null;
    }
  }
}
