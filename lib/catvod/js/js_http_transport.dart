import 'package:m3_catvod/catvod/js/js_spider_engine.dart';
import 'package:m3_catvod/tvbox/tvbox_http_runtime.dart';

/// 为 JS 站源构造一个走受保护传输的取回器。
///
/// 所有 `req()/http()/request()/fetch()` 缺口都由这里补取：DNS/私网守卫、
/// 逐跳重定向检查、Cookie 隔离、响应大小上限与真实状态码/响应头统一由
/// [TvBoxHttpClient] 负责。每个站点/客户端复用一个 client，CookieJar 才能
/// 在多次调用之间保持隔离且连续。
JsHttpFetcher createTvBoxJsHttpFetcher({
  required String siteKey,
  TvBoxHttpClient? client,
  Duration timeout = const Duration(seconds: 12),
  int maxBytes = 8 * 1024 * 1024,
  int maxRedirects = 5,
}) {
  final TvBoxHttpClient transport = client ?? TvBoxHttpClient();
  return (JsHttpRequest request) async {
    final Uri uri = Uri.parse(request.url.trim());
    final HttpResponseData response = await transport.request(
      uri,
      siteKey: siteKey,
      method: request.method,
      headers: request.headers,
      body: request.isPost ? request.body : null,
      timeout: timeout,
      maxBytes: maxBytes,
      maxRedirects: maxRedirects,
    );
    final Map<String, String> responseHeaders = <String, String>{};
    response.headers.forEach((String name, List<String> values) {
      if (values.isNotEmpty) {
        responseHeaders[name] = values.join(', ');
      }
    });
    return JsHttpResponse(
      body: response.text,
      statusCode: response.statusCode,
      headers: responseHeaders,
      url: response.uri.toString(),
    );
  };
}
