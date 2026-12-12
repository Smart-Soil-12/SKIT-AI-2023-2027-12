import 'dart:async';

/// Structured HTTP response wrapper supporting status-aware error handling.
class HttpTransportResult {
  final int statusCode;
  final String body;

  const HttpTransportResult({
    required this.statusCode,
    required this.body,
  });

  bool get isSuccess => statusCode >= 200 && statusCode < 300;
}

/// Web/fallback HTTP transport returning null when offline or unconfigured.
Future<HttpTransportResult?> executeHttpWithStatus({
  required String method,
  required Uri uri,
  Map<String, String>? headers,
  String? body,
  Duration timeout = const Duration(seconds: 4),
}) async {
  return null;
}

/// Backwards-compatible transport returning body on HTTP 2xx, else null.
Future<String?> executeHttpRequest({
  required String method,
  required Uri uri,
  Map<String, String>? headers,
  String? body,
  Duration timeout = const Duration(seconds: 4),
}) async {
  return null;
}
