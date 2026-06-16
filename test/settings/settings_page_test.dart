import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nativee/settings/app_settings.dart';
import 'package:nativee/settings/settings_store.dart';
import 'package:nativee/settings/settings_controller.dart';
import 'package:nativee/settings/settings_page.dart';
import 'package:nativee/theme/app_theme.dart';
import '../support/fake_secret_store.dart';

Future<SettingsController> _controller([AppSettings initial = const AppSettings()]) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return SettingsController(SettingsStore(prefs, FakeSecretStore()), initial: initial);
}

Future<void> _pump(
  WidgetTester tester,
  SettingsController c, {
  ConnectionTester? conn,
  ModelsFetcher? fetch,
}) =>
    tester.pumpWidget(MaterialApp(
      theme: buildDarkTheme(),
      home: SettingsPage(
        controller: c,
        testConnection: conn,
        fetchModels: fetch ?? (_) async => const [],
      ),
    ));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shows online config by default; no backend toggle', (tester) async {
    await _pump(tester, await _controller());
    expect(find.byKey(const Key('providerDropdown')), findsOneWidget);
    expect(find.byKey(const Key('apiKeyField')), findsOneWidget);
    expect(find.byKey(const Key('segLocal')), findsNothing);
    expect(find.byKey(const Key('segOnline')), findsNothing);
    expect(find.byKey(const Key('baseUrlField')), findsNothing); // DeepSeek 预设隐藏
  });

  testWidgets('theme toggle updates controller themeMode', (tester) async {
    final c = await _controller();
    await _pump(tester, c);
    await tester.tap(find.byKey(const Key('themeLight')));
    await tester.pump();
    expect(c.value.themeMode, ThemeMode.light);
    await tester.tap(find.byKey(const Key('themeDark')));
    await tester.pump();
    expect(c.value.themeMode, ThemeMode.dark);
  });

  testWidgets('selecting 自定义 reveals Base URL + free model field', (tester) async {
    final c = await _controller();
    await _pump(tester, c);
    await tester.tap(find.byKey(const Key('providerDropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自定义').last);
    await tester.pumpAndSettle();
    expect(c.value.provider, ApiProvider.custom);
    expect(find.byKey(const Key('baseUrlField')), findsOneWidget);
    expect(find.byKey(const Key('modelField')), findsOneWidget);
  });

  testWidgets('typing custom online fields completes the config', (tester) async {
    final c = await _controller(const AppSettings(provider: ApiProvider.custom));
    await _pump(tester, c);
    await tester.enterText(find.byKey(const Key('baseUrlField')), 'https://x/v1');
    await tester.enterText(find.byKey(const Key('apiKeyField')), 'sk-1');
    await tester.enterText(find.byKey(const Key('modelField')), 'm');
    expect(c.value.online.isComplete, isTrue);
    expect(c.value.online.baseUrl, 'https://x/v1');
  });

  testWidgets('obscure toggle reveals api key', (tester) async {
    await _pump(tester, await _controller());
    expect(tester.widget<TextField>(find.byKey(const Key('apiKeyField'))).obscureText, isTrue);
    await tester.tap(find.byKey(const Key('toggleObscure')));
    await tester.pump();
    expect(tester.widget<TextField>(find.byKey(const Key('apiKeyField'))).obscureText, isFalse);
  });

  testWidgets('fetched models populate the model dropdown', (tester) async {
    final c = await _controller(
        AppSettings.online(provider: ApiProvider.deepseek, apiKey: 'sk', model: ''));
    await _pump(tester, c, fetch: (_) async => ['m1', 'm2']);
    await tester.pump(const Duration(milliseconds: 700)); // 过 fetch 防抖
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('modelDropdown')));
    await tester.pumpAndSettle();
    expect(find.text('m1'), findsWidgets);
    await tester.tap(find.text('m2').last);
    await tester.pumpAndSettle();
    expect(c.value.currentProvider.model, 'm2');
  });

  testWidgets('per-provider keys are retained when switching providers', (tester) async {
    final c = await _controller(
        AppSettings.online(provider: ApiProvider.deepseek, apiKey: 'sk-ds', model: 'deepseek-chat'));
    await _pump(tester, c);
    // 切到 OpenAI,填入它自己的 key
    await tester.tap(find.byKey(const Key('providerDropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OpenAI').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('apiKeyField')), 'sk-oa');
    // 切回 DeepSeek,key 仍在
    await tester.tap(find.byKey(const Key('providerDropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DeepSeek').last);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const Key('apiKeyField'))).controller!.text, 'sk-ds');
    expect(c.value.providers[ApiProvider.openai]!.apiKey, 'sk-oa');
  });

  testWidgets('test connection shows result', (tester) async {
    final c = await _controller(
        AppSettings.online(provider: ApiProvider.custom, baseUrl: 'u', apiKey: 'k', model: 'm'));
    await _pump(tester, c, conn: (cfg) async => (ok: true, message: '连接正常'));
    await tester.ensureVisible(find.byKey(const Key('testConnectionButton')));
    await tester.tap(find.byKey(const Key('testConnectionButton')));
    await tester.pumpAndSettle();
    expect(find.textContaining('连接正常'), findsOneWidget);
  });
}
