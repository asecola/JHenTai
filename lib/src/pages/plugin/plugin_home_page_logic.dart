import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../plugin/plugin_registry.dart';
import '../../plugin/plugin_setting.dart';
import '../../plugin/site_plugin.dart';
import '../../routes/routes.dart';
import '../../utils/route_util.dart';
import '../../utils/toast_util.dart';
import 'plugin_home_page_state.dart';

class PluginHomePageLogic extends GetxController {
  final String bodyId = 'pluginHomeBodyId';

  PluginHomePageState state = PluginHomePageState();

  /// The base url actually used for requests: user customized one or default.
  String baseUrlOf(SitePlugin plugin) {
    return pluginSetting.customBaseUrl(plugin.id) ?? plugin.defaultBaseUrl;
  }

  void handleToggleEnabled(SitePlugin plugin, bool value) {
    pluginSetting.savePluginConfig(plugin.id, enabled: value);
    update([bodyId]);
  }

  void handleTapLibrary(String route) => toRoute(route);

  void handleTapPlugin(SitePlugin plugin) {
    if (!pluginSetting.isEnabled(plugin.id)) {
      toast('pluginDisabledHint'.tr);
      return;
    }
    toRoute(Routes.pluginComicList, arguments: plugin);
  }

  /// Open a plugin's own settings editor (e.g. WebDAV connection fields).
  Future<void> handleEditSettings(BuildContext context, SitePlugin plugin) async {
    await plugin.editSettings(context);
    update([bodyId]);
  }

  /// Let the user override the plugin's main domain (flexible domains rotate);
  /// leaving the field empty resets it to the built-in default.
  Future<void> handleEditBaseUrl(BuildContext context, SitePlugin plugin) async {
    TextEditingController controller = TextEditingController(text: baseUrlOf(plugin));

    bool? confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: Text('pluginEditBaseUrl'.tr),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.url,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'pluginBaseUrl'.tr,
            hintText: 'pluginBaseUrlHint'.tr,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back<bool>(result: false),
            child: Text('cancel'.tr),
          ),
          TextButton(
            onPressed: () => Get.back<bool>(result: true),
            child: Text('OK'.tr),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }
    await pluginSetting.savePluginConfig(plugin.id, baseUrl: controller.text);
    update([bodyId]);
  }
}
