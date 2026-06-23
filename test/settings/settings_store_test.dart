import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nativee/settings/app_settings.dart';
import 'package:nativee/settings/settings_store.dart';
import 'package:nativee/translation/translator.dart';
import '../support/fake_secret_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<SettingsStore> build([FakeSecretStore? secrets]) async {
    final prefs = await SharedPreferences.getInstance();
    return SettingsStore(prefs, secrets ?? FakeSecretStore());
  }

  test('load defaults to empty online config', () async {
    final s = await (await build()).load();
    expect(s.online.isComplete, isFalse);
  });

  test('save then load round-trips', () async {
    final store = await build();
    await store.save(AppSettings.online(
      themeMode: ThemeMode.light,
      provider: ApiProvider.custom,
      baseUrl: 'https://x/v1',
      apiKey: 'sk-1',
      model: 'm',
    ));
    final s = await store.load();
    expect(s.themeMode, ThemeMode.light);
    expect(s.provider, ApiProvider.custom);
    expect(s.online.baseUrl, 'https://x/v1');
    expect(s.online.model, 'm');
    expect(s.online.apiKey, 'sk-1');
  });

  test('per-provider keys round-trip independently', () async {
    final store = await build();
    final s = const AppSettings(provider: ApiProvider.deepseek)
        .withProvider(ApiProvider.deepseek, const ProviderConfig(apiKey: 'sk-ds', model: 'deepseek-chat'))
        .withProvider(ApiProvider.openai, const ProviderConfig(apiKey: 'sk-oa', model: 'gpt-4o'));
    await store.save(s);
    final loaded = await store.load();
    expect(loaded.providers[ApiProvider.deepseek]!.apiKey, 'sk-ds');
    expect(loaded.providers[ApiProvider.openai]!.apiKey, 'sk-oa');
  });

  test('load with no stored keys never reads the keychain', () async {
    final secrets = FakeSecretStore();
    final store = await build(secrets);
    await store.save(const AppSettings()); // 无在线密钥
    secrets.reads = 0;
    await store.load();
    expect(secrets.reads, 0);
  });

  test('api key never written to shared_preferences', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = SettingsStore(prefs, FakeSecretStore());
    await store.save(AppSettings.online(
        provider: ApiProvider.custom, baseUrl: 'u', apiKey: 'sk-secret', model: 'm'));
    final prefValues = prefs.getKeys().map(prefs.get).toList();
    expect(prefValues.contains('sk-secret'), isFalse);
  });

  test('translationMode round-trips (defaults to translate when unset)', () async {
    final store = await build();
    expect((await store.load()).translationMode, TranslationMode.translate);
    await store.save(const AppSettings(translationMode: TranslationMode.ielts));
    expect((await store.load()).translationMode, TranslationMode.ielts);
  });

  test('clearing api key deletes it from secret store', () async {
    final secrets = FakeSecretStore();
    final store = await build(secrets);
    await store.save(AppSettings.online(
        provider: ApiProvider.custom, baseUrl: 'u', apiKey: 'k', model: 'm'));
    await store.save(AppSettings.online(
        provider: ApiProvider.custom, baseUrl: 'u', apiKey: '', model: 'm'));
    expect(secrets.store.isEmpty, isTrue);
  });
}
