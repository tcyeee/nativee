import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nativee/settings/app_settings.dart';
import 'package:nativee/settings/settings_store.dart';
import 'package:nativee/settings/settings_controller.dart';
import 'package:nativee/settings/settings_page.dart';
import '../support/fake_secret_store.dart';

Future<SettingsController> _controller([AppSettings initial = const AppSettings()]) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return SettingsController(SettingsStore(prefs, FakeSecretStore()), initial: initial);
}

Future<void> _pump(WidgetTester tester, SettingsController c, {ConnectionTester? conn}) =>
    tester.pumpWidget(MaterialApp(home: SettingsPage(controller: c, testConnection: conn)));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('local backend shows embedded model card + download placeholder', (tester) async {
    await _pump(tester, await _controller());
    expect(find.text('qwen2.5:7b'), findsOneWidget);
    expect(find.text('即将支持'), findsOneWidget);
    expect(find.byKey(const Key('baseUrlField')), findsNothing);
  });

  testWidgets('tapping 在线 API reveals fields and switches backend', (tester) async {
    final c = await _controller();
    await _pump(tester, c);
    await tester.tap(find.byKey(const Key('segOnline')));
    await tester.pump();
    expect(find.byKey(const Key('baseUrlField')), findsOneWidget);
    expect(c.value.backend, TranslationBackend.online);
  });

  testWidgets('typing online fields updates controller', (tester) async {
    final c = await _controller(const AppSettings(backend: TranslationBackend.online));
    await _pump(tester, c);
    await tester.enterText(find.byKey(const Key('baseUrlField')), 'https://x/v1');
    await tester.enterText(find.byKey(const Key('apiKeyField')), 'sk-1');
    await tester.enterText(find.byKey(const Key('modelField')), 'm');
    expect(c.value.online.isComplete, isTrue);
    expect(c.value.online.baseUrl, 'https://x/v1');
  });

  testWidgets('obscure toggle reveals api key', (tester) async {
    await _pump(tester, await _controller(const AppSettings(backend: TranslationBackend.online)));
    expect(tester.widget<TextField>(find.byKey(const Key('apiKeyField'))).obscureText, isTrue);
    await tester.tap(find.byKey(const Key('toggleObscure')));
    await tester.pump();
    expect(tester.widget<TextField>(find.byKey(const Key('apiKeyField'))).obscureText, isFalse);
  });

  testWidgets('test connection shows result', (tester) async {
    final c = await _controller(const AppSettings(
      backend: TranslationBackend.online,
      online: OnlineConfig(baseUrl: 'u', apiKey: 'k', model: 'm'),
    ));
    await _pump(tester, c, conn: (cfg) async => (ok: true, message: '连接正常'));
    await tester.tap(find.byKey(const Key('testConnectionButton')));
    await tester.pumpAndSettle();
    expect(find.textContaining('连接正常'), findsOneWidget);
  });
}
