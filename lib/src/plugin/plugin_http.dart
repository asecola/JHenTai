import 'dart:io';

import 'package:dio/dio.dart';
import 'package:get/get.dart' hide Response;
import 'package:jhentai/src/network/eh_request.dart';
import 'package:jhentai/src/service/jh_service.dart';
import 'package:jhentai/src/service/log.dart';
import 'package:jhentai/src/setting/network_setting.dart';

import 'plugin_exception.dart';

/// Uniform HTTP layer for site plugins. Reuses the host's network settings
/// (live timeouts and the global proxy override initialized by EHRequest),
/// sends a desktop browser UA and an optional Referer, and wraps failures in
/// [PluginSiteException] so plugins don't depend on Dio directly.
///
/// Domain fronting for plugin sites is reserved for the future: a
/// host->IP mapping can be plugged in as an interceptor similar to
/// EHRequest's; none is enabled in this phase.
PluginHttp pluginHttp = PluginHttp();

class PluginHttpResponse {
  final String body;

  /// Url after redirects, e.g. a random entry redirecting to a comic page.
  final String finalUrl;

  const PluginHttpResponse({required this.body, required this.finalUrl});
}

class PluginHttp with JHLifeCircleBeanErrorCatch implements JHLifeCircleBean {
  static const String userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';

  /// Reserved for a future plugin domain-fronting host->IP table.
  // static const Map<String, List<String>> host2IPs = {};

  late final Dio _dio;

  /// EHRequest initializes the global proxy override (SocksProxy), so plugin
  /// requests must wait for it; timeouts follow [NetworkSetting] live.
  @override
  List<JHLifeCircleBean> get initDependencies => super.initDependencies..addAll([ehRequest, networkSetting]);

  @override
  Future<void> doInitBean() async {
    _dio = Dio(BaseOptions(
      connectTimeout: Duration(milliseconds: networkSetting.connectTimeout.value),
      receiveTimeout: Duration(milliseconds: networkSetting.receiveTimeout.value),
      responseType: ResponseType.plain,
      headers: {'User-Agent': userAgent},
    ));

    ever(networkSetting.connectTimeout, (_) {
      setConnectTimeout(networkSetting.connectTimeout.value);
    });
    ever(networkSetting.receiveTimeout, (_) {
      setReceiveTimeout(networkSetting.receiveTimeout.value);
    });
  }

  @override
  Future<void> doAfterBeanReady() async {}

  void setConnectTimeout(int connectTimeout) {
    _dio.options.connectTimeout = Duration(milliseconds: connectTimeout);
  }

  void setReceiveTimeout(int receiveTimeout) {
    _dio.options.receiveTimeout = Duration(milliseconds: receiveTimeout);
  }

  /// GET [url] and return the body plus the final url after redirects.
  Future<PluginHttpResponse> getString(String url, {String? referer}) async {
    try {
      Response response = await _dio.get(
        url,
        options: Options(headers: {
          if (referer != null) HttpHeaders.refererHeader: referer,
        }),
      );
      return PluginHttpResponse(body: response.data?.toString() ?? '', finalUrl: response.realUri.toString());
    } on DioException catch (e) {
      log.error('PluginHttp getString failed: $url', e);
      throw PluginSiteException(
        message: _describeDioException(e),
        retryable: e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.receiveTimeout,
        statusCode: e.response?.statusCode,
      );
    }
  }

  /// Generic request for plugins whose protocol is not a plain GET of an
  /// html page, e.g. the WebDAV PROPFIND. [body] is sent as-is (the caller
  /// encodes it); response bodies are returned as string. Dio's simple
  /// flat form (no multipart) is used, matching how WebDAV servers are
  /// called from browser-like clients.
  Future<PluginHttpResponse> request(
    String method,
    String url, {
    Map<String, String> headers = const {},
    Object? body,
  }) async {
    try {
      Response response = await _dio.request(
        url,
        data: body,
        options: Options(
          method: method,
          headers: headers,
          // WebDAV PROPFIND replies with 207 Multi-Status; dio treats any
          // 2xx/3xx as success, but be explicit in case a server varies.
          validateStatus: (code) => code != null && code >= 200 && code < 300,
        ),
      );
      return PluginHttpResponse(body: response.data?.toString() ?? '', finalUrl: response.realUri.toString());
    } on DioException catch (e) {
      log.error('PluginHttp request failed: $method $url', e);
      throw PluginSiteException(
        message: _describeDioException(e),
        retryable: e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.receiveTimeout,
        statusCode: e.response?.statusCode,
      );
    }
  }

  /// Download an image as raw bytes with caller-supplied headers (e.g.
  /// WebDAV Authorization). URLs are logged without user info or query so
  /// signed direct links and credentials never appear in log files.
  Future<List<int>> getBytes(String url, {Map<String, String> headers = const {}}) async {
    try {
      Response response = await _dio.get(
        url,
        options: Options(responseType: ResponseType.bytes, headers: headers),
      );
      return List<int>.from(response.data as List<int>);
    } on DioException catch (e) {
      log.error('PluginHttp getBytes failed: ${_safeUrl(url)} (${e.response?.statusCode})');
      throw PluginSiteException(
        message: _describeDioException(e),
        retryable: e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.receiveTimeout,
        statusCode: e.response?.statusCode,
      );
    }
  }

  /// Scheme + host + path only: no user info, no query parameters.
  static String _safeUrl(String url) {
    try {
      Uri uri = Uri.parse(url);
      return '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}${uri.path}';
    } catch (_) {
      return '<invalid url>';
    }
  }

  String _describeDioException(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
        return 'connectionTimeoutHint'.tr;
      case DioExceptionType.receiveTimeout:
        return 'receiveDataTimeoutHint'.tr;
      case DioExceptionType.badResponse:
        return 'HTTP ${e.response?.statusCode}';
      default:
        return 'networkError'.tr;
    }
  }
}
