// lib/services/api_client.dart
// ─── Shared HTTP plumbing: base URL, tokens, refresh-on-401, JSON decoding ────
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show MediaType;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/models.dart';

class ApiClient {
  static const base = 'https://api.nipino-manabu.com/v1';

  static Uri uri(String path) => Uri.parse('$base$path');

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );
  static const _tokenKey   = 'jwt_access_token';
  static const _refreshKey = 'jwt_refresh_token';
  static const _pendingReferralKey = 'pending_referral_code';

  // A referral deep link (nipinomanabu://invite/{code}) is usually tapped by
  // someone who doesn't have an account yet, so claiming it right away 401s
  // (referral/claim requires auth) and the code was previously just dropped
  // on the floor — the entire "install via my link" flow could never work
  // for its actual target audience. Persist it and retry after the user
  // finishes registering/logging in (see AuthProvider).
  static Future<void> savePendingReferralCode(String code) =>
      _storage.write(key: _pendingReferralKey, value: code);
  static Future<String?> getPendingReferralCode() =>
      _storage.read(key: _pendingReferralKey);
  static Future<void> clearPendingReferralCode() =>
      _storage.delete(key: _pendingReferralKey);

  // Set once at app startup (see main.dart) so a hard-401 (refresh token
  // also expired/invalid) can route back to the login screen instead of
  // leaving every screen stuck on a generic "failed to load" forever, since
  // subsequent requests keep going out unauthenticated after tokens clear.
  static VoidCallback? onSessionExpired;
  static bool _sessionExpiredFired = false;

  static Future<String?> getToken()   => _storage.read(key: _tokenKey);
  static Future<String?> getRefresh() => _storage.read(key: _refreshKey);
  static Future<void> saveTokens(String a, String r) async {
    await _storage.write(key: _tokenKey,   value: a);
    await _storage.write(key: _refreshKey, value: r);
    _sessionExpiredFired = false; // fresh session — ready to fire again later
  }
  static Future<void> clearTokens() async => _storage.deleteAll();

  static void _notifySessionExpired() {
    if (_sessionExpiredFired) return; // avoid re-firing for every concurrent 401
    _sessionExpiredFired = true;
    onSessionExpired?.call();
  }

  static Future<Map<String,String>> headers({bool auth = true}) async {
    final h = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'X-App-Version': '1.0.0',
    };
    if (auth) {
      final t = await getToken();
      if (t != null) h['Authorization'] = 'Bearer $t';
    }
    return h;
  }

  static Future<bool> _refresh() async {
    final r = await getRefresh();
    if (r == null) { _notifySessionExpired(); return false; }
    try {
      final res = await http.post(uri('/auth/refresh'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'refresh_token': r}));
      if (res.statusCode == 200) {
        final d = jsonDecode(res.body);
        await saveTokens(d['access_token'], d['refresh_token']);
        return true;
      }
    } catch (_) {}
    await clearTokens();
    _notifySessionExpired();
    return false;
  }

  // Every verb retries once after a successful token refresh so an expired
  // access token surfaces as data rather than as a spurious error.
  static Future<http.Response> _withRefresh(
    Future<http.Response> Function() send, {
    bool auth = true,
  }) async {
    final res = await send();
    if (res.statusCode == 401 && auth && await _refresh()) return send();
    return res;
  }

  static Future<http.Response> get(String path) =>
      _withRefresh(() async => http.get(uri(path), headers: await headers()));

  static Future<http.Response> post(String path, Map<String,dynamic> body,
          {bool auth = true}) =>
      _withRefresh(
        () async => http.post(uri(path),
            headers: await headers(auth: auth), body: jsonEncode(body)),
        auth: auth,
      );

  static Future<http.Response> put(String path, Map<String,dynamic> body) =>
      _withRefresh(() async => http.put(uri(path),
          headers: await headers(), body: jsonEncode(body)));

  static Future<http.Response> delete(String path, {Map<String,dynamic>? body}) =>
      _withRefresh(() async => http.delete(uri(path),
          headers: await headers(),
          body: body != null ? jsonEncode(body) : null));

  static Future<http.Response> uploadFile(String path, String filePath,
      MediaType contentType) async {
    final req = http.MultipartRequest('POST', uri(path));
    final token = await getToken();
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    req.files.add(await http.MultipartFile.fromPath('file', filePath,
        contentType: contentType));
    return http.Response.fromStream(await req.send());
  }

  static ApiResponse<T> networkError<T>() =>
      ApiResponse(success: false, error: 'Network error', statusCode: 0);

  /// Sends [request] and maps the decoded body with [onData] when the response
  /// carries [okStatus]; any other status becomes a failure carrying the
  /// server's `message`.
  static Future<ApiResponse<T>> send<T>(
    Future<http.Response> Function() request, {
    FutureOr<T> Function(Map<String,dynamic> body)? onData,
    int okStatus = 200,
  }) async {
    try {
      final res  = await request();
      final body = jsonDecode(res.body) as Map<String,dynamic>;
      if (res.statusCode == okStatus) {
        return ApiResponse(
          success: true,
          data: onData == null ? null : await onData(body),
          statusCode: res.statusCode,
          raw: body,
        );
      }
      return ApiResponse(
          success: false, error: body['message'], statusCode: res.statusCode);
    } catch (_) { return networkError<T>(); }
  }

  /// Variant for endpoints whose outcome is reported by the body's `success`
  /// flag rather than by the status code.
  static Future<ApiResponse<T>> sendFlagged<T>(
    Future<http.Response> Function() request, {
    T Function(Map<String,dynamic> body)? onData,
  }) async {
    try {
      final res  = await request();
      final body = jsonDecode(res.body) as Map<String,dynamic>;
      final ok   = body['success'] ?? false;
      return ApiResponse(
        success: ok,
        data: onData == null ? null : onData(body),
        error: body['message'],
        statusCode: res.statusCode,
        raw: body,
      );
    } catch (_) { return networkError<T>(); }
  }

  static List<T> parseList<T>(
          dynamic raw, T Function(Map<String,dynamic> json) fromJson) =>
      (raw as List).map((e) => fromJson(e as Map<String,dynamic>)).toList();
}
