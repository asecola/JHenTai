import 'dart:convert';

import 'package:jhentai/src/enum/config_enum.dart';
import 'package:jhentai/src/service/jh_service.dart';
import 'package:jhentai/src/service/log.dart';

/// Per-plugin user settings: enabled flag and custom base url, persisted in
/// the local_config table via the standard config storage bean (no schema
/// change).
PluginSetting pluginSetting = PluginSetting();

class PluginSiteConfig {
  bool enabled;
  String? baseUrl;

  /// WebDAV extension fields. Stored as plain strings in the local_config
  /// table - the password is stored in clear text, a risk documented in
  /// lib/src/plugin/README.md; encryption is out of scope for now.
  String? webdavServer;
  String? webdavUsername;
  String? webdavPassword;
  String? webdavRootPath;

  /// 115 (OpenList) extension fields. Same clear-text trade-off as WebDAV:
  /// credentials live in the local_config table - see lib/src/plugin/README.md.
  String? openlistServer;
  String? openlistUsername;
  String? openlistPassword;
  String? openlistToken;
  String? openlistRootPath;

  PluginSiteConfig({required this.enabled, this.baseUrl});

  factory PluginSiteConfig.fromJson(Map json) {
    return PluginSiteConfig(
        enabled: json['enabled'] ?? true,
        baseUrl: json['baseUrl'],
      )
      ..webdavServer = json['webdavServer']
      ..webdavUsername = json['webdavUsername']
      ..webdavPassword = json['webdavPassword']
      ..webdavRootPath = json['webdavRootPath']
      ..openlistServer = json['openlistServer']
      ..openlistUsername = json['openlistUsername']
      ..openlistPassword = json['openlistPassword']
      ..openlistToken = json['openlistToken']
      ..openlistRootPath = json['openlistRootPath'];
  }

  Map<String, dynamic> toJson() {
    return {
      'enabled': enabled,
      if (baseUrl != null) 'baseUrl': baseUrl,
      if (webdavServer != null) 'webdavServer': webdavServer,
      if (webdavUsername != null) 'webdavUsername': webdavUsername,
      if (webdavPassword != null) 'webdavPassword': webdavPassword,
      if (webdavRootPath != null) 'webdavRootPath': webdavRootPath,
      if (openlistServer != null) 'openlistServer': openlistServer,
      if (openlistUsername != null) 'openlistUsername': openlistUsername,
      if (openlistPassword != null) 'openlistPassword': openlistPassword,
      if (openlistToken != null) 'openlistToken': openlistToken,
      if (openlistRootPath != null) 'openlistRootPath': openlistRootPath,
    };
  }
}

class PluginSetting
    with JHLifeCircleBeanWithConfigStorage
    implements JHLifeCircleBean {
  final Map<String, PluginSiteConfig> _configs = {};

  @override
  ConfigEnum get configEnum => ConfigEnum.pluginSetting;

  /// Enabled by default so a fresh install can use a plugin immediately.
  bool isEnabled(String pluginId) => _configs[pluginId]?.enabled ?? true;

  /// Custom base url set by the user, null when unset or blank.
  String? customBaseUrl(String pluginId) {
    String? baseUrl = _configs[pluginId]?.baseUrl?.trim();
    return (baseUrl == null || baseUrl.isEmpty) ? null : baseUrl;
  }

  PluginSiteConfig configOf(String pluginId) =>
      _configs.putIfAbsent(pluginId, () => PluginSiteConfig(enabled: true));

  /// WebDAV extension: the four connection fields of a plugin config, blank
  /// normalized to null so callers only deal with 'unset or value'.
  String? webdavServerOf(String pluginId) =>
      _normalized(_configs[pluginId]?.webdavServer);
  String? webdavUsernameOf(String pluginId) =>
      _normalized(_configs[pluginId]?.webdavUsername);
  String? webdavPasswordOf(String pluginId) =>
      _configs[pluginId]?.webdavPassword;
  String? webdavRootPathOf(String pluginId) =>
      _normalized(_configs[pluginId]?.webdavRootPath);

  static String? _normalized(String? value) {
    String trimmed = (value ?? '').trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Persist the WebDAV connection fields; blank values reset to unset.
  Future<void> saveWebdavConfig(
    String pluginId, {
    required String server,
    required String username,
    required String password,
    required String rootPath,
  }) async {
    PluginSiteConfig config = configOf(pluginId);
    config.webdavServer = _normalized(server);
    config.webdavUsername = _normalized(username);
    config.webdavPassword = password;
    config.webdavRootPath = _normalized(rootPath);
    log.info(
      'saveWebdavConfig $pluginId server:${config.webdavServer} root:${config.webdavRootPath}',
    );
    await saveBeanConfig();
  }

  /// 115/OpenList extension accessors; blank values normalize to null so
  /// callers only deal with 'unset or value'. The password keeps its raw form
  /// (passwords legitimately contain surrounding spaces).
  String? openlistServerOf(String pluginId) =>
      _normalized(_configs[pluginId]?.openlistServer);
  String? openlistUsernameOf(String pluginId) =>
      _normalized(_configs[pluginId]?.openlistUsername);
  String? openlistPasswordOf(String pluginId) =>
      _configs[pluginId]?.openlistPassword;
  String? openlistTokenOf(String pluginId) =>
      _normalized(_configs[pluginId]?.openlistToken);
  String? openlistRootPathOf(String pluginId) =>
      _normalized(_configs[pluginId]?.openlistRootPath);

  /// Persist the 115/OpenList connection fields; blank values reset to unset.
  /// [token] is optional: when present it is used as-is, otherwise the
  /// username/password pair logs in through /api/auth/login.
  Future<void> saveOpenlistConfig(
    String pluginId, {
    required String server,
    required String username,
    required String password,
    required String token,
    required String rootPath,
  }) async {
    PluginSiteConfig config = configOf(pluginId);
    config.openlistServer = _normalized(server);
    config.openlistUsername = _normalized(username);
    config.openlistPassword = password;
    config.openlistToken = _normalized(token);
    config.openlistRootPath = _normalized(rootPath);
    log.info(
      'saveOpenlistConfig ' +
          pluginId +
          ' server:' +
          (config.openlistServer ?? '') +
          ' root:' +
          (config.openlistRootPath ?? ''),
    );
    await saveBeanConfig();
  }

  Future<void> savePluginConfig(
    String pluginId, {
    bool? enabled,
    String? baseUrl,
  }) async {
    PluginSiteConfig config = configOf(pluginId);
    if (enabled != null) {
      config.enabled = enabled;
    }
    if (baseUrl != null) {
      String trimmed = baseUrl.trim();
      config.baseUrl = trimmed.isEmpty ? null : trimmed;
    }
    log.info(
      'savePluginConfig $pluginId enabled:${config.enabled} baseUrl:${config.baseUrl}',
    );
    await saveBeanConfig();
  }

  @override
  void applyBeanConfig(String configString) {
    Map map = jsonDecode(configString);
    _configs.clear();
    map.forEach((pluginId, value) {
      if (value is Map) {
        _configs[pluginId] = PluginSiteConfig.fromJson(value);
      }
    });
  }

  @override
  String toConfigString() {
    return jsonEncode(
      _configs.map((key, value) => MapEntry(key, value.toJson())),
    );
  }

  @override
  Future<void> doInitBean() async {}

  @override
  void doAfterBeanReady() {}
}
