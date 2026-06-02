import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_settings.dart';

/// 密钥存储抽象,便于测试。生产实现包 flutter_secure_storage。
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// macOS 钥匙串实现。
class KeychainSecretStore implements SecretStore {
  final FlutterSecureStorage _storage;
  const KeychainSecretStore([this._storage = const FlutterSecureStorage()]);

  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) => _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// 设置持久化:非密钥进 SharedPreferences,API Key 进 SecretStore(Keychain)。
class SettingsStore {
  static const _kBackend = 'settings.backend';
  static const _kBaseUrl = 'settings.online.baseUrl';
  static const _kModel = 'settings.online.model';
  static const _secretApiKey = 'settings.online.apiKey';

  final SharedPreferences _prefs;
  final SecretStore _secrets;

  const SettingsStore(this._prefs, this._secrets);

  Future<AppSettings> load() async {
    final backend = _prefs.getString(_kBackend) == 'online'
        ? TranslationBackend.online
        : TranslationBackend.local;
    final apiKey = await _secrets.read(_secretApiKey) ?? '';
    return AppSettings(
      backend: backend,
      online: OnlineConfig(
        baseUrl: _prefs.getString(_kBaseUrl) ?? '',
        model: _prefs.getString(_kModel) ?? '',
        apiKey: apiKey,
      ),
    );
  }

  Future<void> save(AppSettings s) async {
    await _prefs.setString(_kBackend, s.backend == TranslationBackend.online ? 'online' : 'local');
    await _prefs.setString(_kBaseUrl, s.online.baseUrl);
    await _prefs.setString(_kModel, s.online.model);
    if (s.online.apiKey.isEmpty) {
      await _secrets.delete(_secretApiKey);
    } else {
      await _secrets.write(_secretApiKey, s.online.apiKey);
    }
  }
}
