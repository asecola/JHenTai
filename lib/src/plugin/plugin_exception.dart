/// Error type thrown by the plugin layer, wrapping network and parse
/// failures so that plugin pages don't depend on Dio directly.
class PluginSiteException implements Exception {
  final String message;

  /// Whether a retry may resolve the failure, e.g. timeouts.
  final bool retryable;

  /// HTTP status code when the failure is a bad response, e.g. 401 for a
  /// failed WebDAV login. Null for network/parse failures.
  final int? statusCode;

  PluginSiteException({required this.message, this.retryable = false, this.statusCode});

  @override
  String toString() => message;
}
