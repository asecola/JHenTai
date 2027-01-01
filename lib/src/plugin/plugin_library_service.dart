import 'package:get/get.dart';

import '../enum/config_enum.dart';
import '../service/jh_service.dart';
import 'plugin_library_data.dart';

/// Singleton bean persisting favorites, watch history and custom tags in the
/// local_config table (key: pluginLibrary), with no database schema change.
/// Extends GetxController so every library page can rebuild via GetBuilder when
/// any of these records change.
PluginLibraryService pluginLibrary = PluginLibraryService();

class PluginLibraryService extends GetxController
    with JHLifeCircleBeanWithConfigStorage
    implements JHLifeCircleBean {
  final PluginLibraryData data = PluginLibraryData();

  @override
  ConfigEnum get configEnum => ConfigEnum.pluginLibrary;

  @override
  Future<void> doInitBean() async {
    Get.put(this, permanent: true);
  }

  @override
  void doAfterBeanReady() {}

  @override
  void applyBeanConfig(String configString) => data.applyConfigString(configString);

  @override
  String toConfigString() => data.toConfigString();

  List<PluginComicSnapshot> get favorites => data.favorites;

  List<PluginHistoryEntry> get history => data.history;

  List<String> get allCustomTags => data.allCustomTags;

  bool isFavorite(String pluginId, String comicId) =>
      data.isFavorite(pluginId, comicId);

  List<String> customTagsOf(String pluginId, String comicId) =>
      data.customTagsOf(pluginId, comicId);

  bool hasCustomTag(String pluginId, String comicId, String tag) =>
      data.hasCustomTag(pluginId, comicId, tag);

  Future<bool> toggleFavorite(PluginComicSnapshot comic) async {
    bool result = data.toggleFavorite(comic);
    await saveBeanConfig();
    update();
    return result;
  }

  Future<void> removeFavorite(String pluginId, String comicId) async {
    if (!data.removeFavorite(pluginId, comicId)) {
      return;
    }
    await saveBeanConfig();
    update();
  }

  Future<void> recordHistory(
    PluginComicSnapshot comic, {
    int? readPage,
  }) async {
    data.recordHistory(comic, readPage: readPage);
    await saveBeanConfig();
    update();
  }

  Future<void> updateHistoryReadPage(
    String pluginId,
    String comicId,
    int readPage,
  ) async {
    if (!data.updateHistoryReadPage(pluginId, comicId, readPage)) {
      return;
    }
    await saveBeanConfig();
    update();
  }

  Future<void> removeHistory(String pluginId, String comicId) async {
    if (!data.removeHistory(pluginId, comicId)) {
      return;
    }
    await saveBeanConfig();
    update();
  }

  Future<void> clearHistory() async {
    if (!data.clearHistory()) {
      return;
    }
    await saveBeanConfig();
    update();
  }

  Future<bool> addCustomTag(
    String pluginId,
    String comicId,
    String tag,
  ) async {
    bool result = data.addCustomTag(pluginId, comicId, tag);
    if (result) {
      await saveBeanConfig();
      update();
    }
    return result;
  }

  Future<bool> removeCustomTag(
    String pluginId,
    String comicId,
    String tag,
  ) async {
    bool result = data.removeCustomTag(pluginId, comicId, tag);
    if (result) {
      await saveBeanConfig();
      update();
    }
    return result;
  }
}
