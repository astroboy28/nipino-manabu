// lib/services/api_error.dart
// ─── Shared failure classification + non-fatal reporting for API calls ───────
// Every API method used to collapse any thrown exception into a hardcoded
// "Network error" and drop the exception itself, so a JSON parse failure, a
// TLS failure and an HTML 500 page were indistinguishable both to the user
// and in Crashlytics (nothing was ever recorded).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/models.dart';

/// True when [error] means "the request never reached a working server", as
/// opposed to the server answering with something unusable.
bool isTransportError(Object error) =>
    error is SocketException ||
    error is HandshakeException ||
    error is HttpException ||
    error is http.ClientException ||
    error is TimeoutException;

String describeApiError(Object error) {
  if (isTransportError(error)) {
    return 'Network error. Check your connection and try again.';
  }
  if (error is FormatException) {
    return 'Unexpected response from the server. Please try again.';
  }
  return 'Something went wrong. Please try again.';
}

/// Records a non-fatal so failures that are handled gracefully in the UI are
/// still visible in Crashlytics instead of vanishing.
void reportApiError(String context, Object error, StackTrace? stack) {
  if (kDebugMode) debugPrint('[$context] $error');
  try {
    FirebaseCrashlytics.instance
        .recordError(error, stack, reason: context, fatal: false);
  } catch (reportingError) {
    // Reporting must never throw over the failure it is reporting (e.g. when
    // Firebase.initializeApp() didn't run or failed), or the original error
    // gets replaced by a confusing one from the reporting path itself.
    debugPrint('[$context] $error (not reported: $reportingError)');
  }
}

/// Reports [error] and turns it into a failed [ApiResponse].
ApiResponse<T> apiFailure<T>(String context, Object error, StackTrace? stack) {
  reportApiError(context, error, stack);
  return ApiResponse(
      success: false, error: describeApiError(error), statusCode: 0);
}

/// Decodes a JSON object body, tolerating error pages (HTML/empty bodies) that
/// upstream proxies return for 5xx responses.
Map<String, dynamic> decodeJsonBody(String context, http.Response res) {
  if (res.body.isEmpty) return const {};
  try {
    final decoded = jsonDecode(res.body);
    if (decoded is Map<String, dynamic>) return decoded;
    return {'_raw': decoded};
  } on FormatException catch (e, s) {
    reportApiError('$context:non_json_body(${res.statusCode})', e, s);
    return const {};
  }
}

/// Message for a non-2xx response: the server's own message when it sent one,
/// otherwise something that still tells the user (and us) the status code.
String httpErrorMessage(Map<String, dynamic> body, int statusCode) {
  final message = body['message'];
  if (message is String && message.isNotEmpty) return message;
  if (statusCode >= 500) return 'Server error ($statusCode). Please try again.';
  return 'Request failed ($statusCode).';
}
