import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'settings/settings_controller.dart';
import 'settings/settings_store.dart';
import 'translation_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  final store = SettingsStore(prefs, const KeychainSecretStore());
  final settings = SettingsController(store);
  await settings.load();

  runApp(NativeeApp(settings: settings));
}

class NativeeApp extends StatelessWidget {
  final SettingsController settings;
  const NativeeApp({super.key, required this.settings});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nativee',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF1e1e2e),
        colorScheme: const ColorScheme.dark(
          surface: Color(0xFF181825),
          primary: Color(0xFF89b4fa),
        ),
      ),
      home: TranslationPage(settings: settings),
    );
  }
}
