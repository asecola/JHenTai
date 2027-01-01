import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../config/ui_config.dart';
import '../../plugin/plugin_library_service.dart';
import '../../plugin/plugin_registry.dart';
import '../../plugin/plugin_setting.dart';
import '../../plugin/site_plugin.dart';
import '../../routes/routes.dart';
import '../layout/mobile_v2/notification/tap_menu_button_notification.dart';
import 'plugin_home_page_logic.dart';

/// Entry page listing all registered site plugins with their enable switch
/// and main domain editing. Tapping an enabled plugin opens its comic list.
class PluginHomePage extends StatelessWidget {
  final bool showMenuButton;

  const PluginHomePage({Key? key, this.showMenuButton = false}) : super(key: key);

  PluginHomePageLogic get logic => Get.put<PluginHomePageLogic>(PluginHomePageLogic(), permanent: true);

  @override
  Widget build(BuildContext context) {
    return GetBuilder<PluginHomePageLogic>(
      id: logic.bodyId,
      global: false,
      init: logic,
      builder: (_) => Scaffold(
        backgroundColor: UIConfig.backGroundColor(context),
        appBar: AppBar(
          leading: showMenuButton
              ? IconButton(
                  icon: const Icon(Icons.menu, size: 20),
                  onPressed: () => TapMenuButtonNotification().dispatch(context),
                )
              : null,
          title: Text('plugin'.tr),
          centerTitle: true,
        ),
        body: SafeArea(
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 24 + MediaQuery.paddingOf(context).bottom),
            children: [
              _buildLibraryEntry(context, Icons.favorite_outline, 'pluginFavorites', () => pluginLibrary.favorites.length, Routes.pluginFavorites),
              const SizedBox(height: 12),
              _buildLibraryEntry(context, Icons.history, 'pluginHistory', () => pluginLibrary.history.length, Routes.pluginHistory),
              const SizedBox(height: 12),
              for (SitePlugin plugin in PluginRegistry.plugins) ...[
                _buildPluginCard(context, plugin),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLibraryEntry(
    BuildContext context,
    IconData icon,
    String labelKey,
    int Function() countOf,
    String route,
  ) {
    return GetBuilder<PluginLibraryService>(
      builder: (_) => Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => logic.handleTapLibrary(route),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Icon(icon, size: 22, color: UIConfig.primaryColor(context)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    labelKey.tr,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                  ),
                ),
                Text('${countOf()}', style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.outline)),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right, size: 20, color: Theme.of(context).colorScheme.outline),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPluginCard(BuildContext context, SitePlugin plugin) {
    bool enabled = pluginSetting.isEnabled(plugin.id);

    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => logic.handleTapPlugin(plugin),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Icon(
                plugin.iconData,
                size: 24,
                color: enabled ? UIConfig.primaryColor(context) : Theme.of(context).disabledColor,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      plugin.name,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500, height: 1.3),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      plugin.settingsSummary?.tr ?? logic.baseUrlOf(plugin),
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        color: UIConfig.settingPageListTileSubTitleColor(context),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (plugin.hasSettings)
                IconButton(
                  icon: const Icon(Icons.settings_outlined, size: 20),
                  tooltip: 'pluginEditSettings'.tr,
                  onPressed: () => logic.handleEditSettings(context, plugin),
                )
              else if (plugin.editableBaseUrl)
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  tooltip: 'pluginEditBaseUrl'.tr,
                  onPressed: () => logic.handleEditBaseUrl(context, plugin),
                ),
              Switch(value: enabled, onChanged: (value) => logic.handleToggleEnabled(plugin, value)),
            ],
          ),
        ),
      ),
    );
  }
}
