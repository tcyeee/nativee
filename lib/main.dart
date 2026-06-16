import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'settings/settings_controller.dart';
import 'settings/settings_store.dart';
import 'theme/app_theme.dart';
import 'translation_page.dart';
import 'window/window_chrome.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  final store = SettingsStore(prefs, const KeychainSecretStore());
  final settings = SettingsController(store);
  await settings.load();

  runApp(NativeeApp(settings: settings));
}

class NativeeApp extends StatefulWidget {
  final SettingsController settings;
  const NativeeApp({super.key, required this.settings});

  @override
  State<NativeeApp> createState() => _NativeeAppState();
}

class _NativeeAppState extends State<NativeeApp> with WidgetsBindingObserver {
  Brightness? _pushed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.settings.addListener(_syncTitlebar);
    // 首帧后推送一次,保证启动即与当前主题一致。
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncTitlebar());
  }

  // 系统亮度变化(themeMode == system 时)需重新校正标题栏。
  @override
  void didChangePlatformBrightness() => _syncTitlebar();

  /// 由 themeMode + 系统亮度算出有效亮度,变化时推给原生窗口。
  void _syncTitlebar() {
    final platform = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    final effective = switch (widget.settings.value.themeMode) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system => platform,
    };
    if (effective == _pushed) return;
    _pushed = effective;
    WindowChrome.setBrightness(effective);
  }

  @override
  void dispose() {
    widget.settings.removeListener(_syncTitlebar);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 监听设置变更,主题模式切换时重建 MaterialApp。
    return AnimatedBuilder(
      animation: widget.settings,
      builder: (context, _) => MaterialApp(
        title: 'Nativee',
        debugShowCheckedModeBanner: false,
        theme: buildLightTheme(),
        darkTheme: buildDarkTheme(),
        themeMode: widget.settings.value.themeMode,
        home: TranslationPage(settings: widget.settings),
      ),
    );
  }
}
