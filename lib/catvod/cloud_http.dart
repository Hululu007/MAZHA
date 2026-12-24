// P11: shared HTTP transport for cloud-drive protocol clients.
//
// The transport keeps the network guard/cookie/redirect handling in one place.
// Cookie state is managed explicitly by the protocol clients (through
// [mergeSetCookies]) so a shared [TvBoxHttpClient] jar never bleeds session
// material between accounts or shares.
import 'package:m3_catvod/tvbox/tvbox_http_runtime.dart';

class CloudHttpRequest {
  const CloudHttpRequest({
    required this.method,
    required this.uri,
    this.headers = const <String, String>{},
    this.body,
  });

  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final String? body;
}

class CloudHttpResponse {
  const CloudHttpResponse({
    required this.statusCode,
    required this.body,
    this.setCookies = const <String>[],
  });

  final int statusCode;
  final String body;
  final List<String> setCookies;
}

abstract class CloudHttpTransport {
  Future<CloudHttpResponse> send(CloudHttpRequest request);
}

class CloudPanException implements Exception {
  const CloudPanException(
    this.code,
    this.message, {
    this.needsAuth = false,
    this.retryable = false,
  });

  final String code;
  final String message;
  final bool needsAuth;
  final bool retryable;

  @override
  String toString() => 'CloudPanException($code): $message';
}

class TvBoxCloudHttpTransport implements CloudHttpTransport {
  TvBoxCloudHttpTransport({TvBoxHttpClient? client})
    : _client = client ?? TvBoxHttpClient();

  final TvBoxHttpClient _client;
  int _seq = 0;

  @override
  Future<CloudHttpResponse> send(CloudHttpRequest request) async {
    // A unique site key keeps the client jar empty; callers pass the Cookie
    // header explicitly and merge Set-Cookie themselves after every hop.
    final HttpResponseData response = await _client.request(
      request.uri,
      siteKey: 'cloud-api-${_seq++}',
      method: request.method,
      headers: request.headers,
      body: request.body,
      timeout: const Duration(seconds: 20),
      maxBytes: 8 * 1024 * 1024,
      maxRedirects: 5,
    );
    final List<String> setCookies =
        response.headers['set-cookie'] ?? const <String>[];
    return CloudHttpResponse(
      statusCode: response.statusCode,
      body: response.text,
      setCookies: setCookies,
    );
  }
}
