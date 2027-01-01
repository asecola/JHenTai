class PluginLibraryListMode {
  final String name;
  const PluginLibraryListMode._(this.name);

  static const PluginLibraryListMode favorites = PluginLibraryListMode._('favorites');
  static const PluginLibraryListMode history = PluginLibraryListMode._('history');
}

class PluginLibraryListPageState {
  final PluginLibraryListMode mode;

  /// Selected custom tag to filter this list, null shows everything.
  String? selectedTag;

  PluginLibraryListPageState({required this.mode});
}
