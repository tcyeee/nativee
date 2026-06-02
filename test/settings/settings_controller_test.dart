import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nativee/settings/app_settings.dart';
import 'package:nativee/settings/settings_store.dart';
import 'package:nativee/settings/settings_controller.dart';
import '../support/fake_secret_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<SettingsController> build([SettingsStore? store]) async {
    final prefs = await SharedPreferences.getInstance();
    return SettingsController(store ?? SettingsStore(prefs, FakeSecretStore()));
  }

  test('update changes value and notifies once', () async {
    final c = await build();
    var n = 0;
    c.addListener(() => n++);
    c.update(c.value.copyWith(backend: TranslationBackend.online));
    expect(c.value.backend, TranslationBackend.online);
    expect(n, 1);
  });

  test('update with identical value does not notify', () async {
    final c = await build();
    var n = 0;
    c.addListener(() => n++);
    c.update(c.value);
    expect(n, 0);
  });

  test('persist writes through; a fresh controller loads it back', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = SettingsStore(prefs, FakeSecretStore());
    final c = await build(store);
    c.update(const AppSettings(
      backend: TranslationBackend.online,
      online: OnlineConfig(baseUrl: 'u', apiKey: 'k', model: 'm'),
    ));
    await c.persist();
    final c2 = SettingsController(store);
    await c2.load();
    expect(c2.value.backend, TranslationBackend.online);
    expect(c2.value.online.apiKey, 'k');
  });
}
