import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

/// Native `dart:io` HTTP transport returning status code and response body.
Future<HttpTransportResult?> executeHttpWithStatus({
  required String method,
  required Uri uri,
  Map<String, String>? headers,
  String? body,
  Duration timeout = const Duration(seconds: 4),
}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final request = await client.openUrl(method, uri).timeout(timeout);
    headers?.forEach((key, value) => request.headers.set(key, value));
    if (body != null) {
      request.write(body);
    }
    final response = await request.close().timeout(timeout);
    final responseBody =
        await response.transform(utf8.decoder).join().timeout(timeout);
    return HttpTransportResult(
      statusCode: response.statusCode,
      body: responseBody,
    );
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// Native `dart:io` HTTP transport for Android/Desktop FastAPI communication.
/// Returns response body on HTTP 2xx, or null if server is unreachable.
Future<String?> executeHttpRequest({
  required String method,
  required Uri uri,
  Map<String, String>? headers,
  String? body,
  Duration timeout = const Duration(seconds: 4),
}) async {
  final result = await executeHttpWithStatus(
    method: method,
    uri: uri,
    headers: headers,
    body: body,
    timeout: timeout,
  );
  if (result != null && result.isSuccess) {
    return result.body;
  }
  return null;
}
