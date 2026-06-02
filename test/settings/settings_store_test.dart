import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nativee/settings/app_settings.dart';
import 'package:nativee/settings/settings_store.dart';
import '../support/fake_secret_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<SettingsStore> build([FakeSecretStore? secrets]) async {
    final prefs = await SharedPreferences.getInstance();
    return SettingsStore(prefs, secrets ?? FakeSecretStore());
  }

  test('load defaults to local with empty online config', () async {
    final s = await (await build()).load();
    expect(s.backend, TranslationBackend.local);
    expect(s.online.isComplete, isFalse);
  });

  test('save then load round-trips', () async {
    final store = await build();
    await store.save(const AppSettings(
      backend: TranslationBackend.online,
      online: OnlineConfig(baseUrl: 'https://x/v1', apiKey: 'sk-1', model: 'm'),
    ));
    final s = await store.load();
    expect(s.backend, TranslationBackend.online);
    expect(s.online.baseUrl, 'https://x/v1');
    expect(s.online.model, 'm');
    expect(s.online.apiKey, 'sk-1');
  });

  test('api key never written to shared_preferences', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = SettingsStore(prefs, FakeSecretStore());
    await store.save(const AppSettings(
      online: OnlineConfig(baseUrl: 'u', apiKey: 'sk-secret', model: 'm'),
    ));
    final prefValues = prefs.getKeys().map(prefs.get).toList();
    expect(prefValues.contains('sk-secret'), isFalse);
  });

  test('clearing api key deletes it from secret store', () async {
    final secrets = FakeSecretStore();
    final store = await build(secrets);
    await store.save(const AppSettings(online: OnlineConfig(baseUrl: 'u', apiKey: 'k', model: 'm')));
    await store.save(const AppSettings(online: OnlineConfig(baseUrl: 'u', apiKey: '', model: 'm')));
    expect(secrets.store.isEmpty, isTrue);
  });
}
