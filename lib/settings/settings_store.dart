import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../translation/translator.dart' show TranslationMode;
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
  // 用传统文件钥匙串而非 data-protection 钥匙串:后者需要 keychain-access-groups
  // 权限,而该权限要求开发者证书签名;本项目用 ad-hoc 签名(无 Team),否则写入钥匙串
  // 会报 errSecMissingEntitlement(-34018)。
  const KeychainSecretStore([
    this._storage = const FlutterSecureStorage(
      mOptions: MacOsOptions(useDataProtectionKeyChain: false),
    ),
  ]);

  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) => _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// 设置持久化:非密钥进 SharedPreferences,各供应商 API Key 进 SecretStore(Keychain)。
///
/// 钥匙串读取仅发生在「确实存过密钥」的供应商上(由 prefs 的 hasKey 标记判断),
/// 避免每次启动都因 ad-hoc 签名而弹出系统密码框 —— 未配置在线密钥时启动零钥匙串访问。
class SettingsStore {
  static const _kThemeMode = 'settings.themeMode';
  static const _kTranslationMode = 'settings.translationMode';
  static const _kProvider = 'settings.provider';

  final SharedPreferences _prefs;
  final SecretStore _secrets;

  const SettingsStore(this._prefs, this._secrets);

  static String _providerId(ApiProvider p) => p.name;
  static String _baseUrlKey(ApiProvider p) => 'settings.online.${_providerId(p)}.baseUrl';
  static String _modelKey(ApiProvider p) => 'settings.online.${_providerId(p)}.model';
  static String _hasKeyKey(ApiProvider p) => 'settings.online.${_providerId(p)}.hasKey';
  static String _apiKeySecret(ApiProvider p) => 'settings.online.apiKey.${_providerId(p)}';

  Future<AppSettings> load() async {
    final themeMode = switch (_prefs.getString(_kThemeMode)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    final translationMode = switch (_prefs.getString(_kTranslationMode)) {
      'ielts' => TranslationMode.ielts,
      _ => TranslationMode.translate,
    };
    final provider = _providerFromName(_prefs.getString(_kProvider));

    final providers = <ApiProvider, ProviderConfig>{};
    for (final p in ApiProvider.values) {
      final baseUrl = _prefs.getString(_baseUrlKey(p)) ?? '';
      final model = _prefs.getString(_modelKey(p)) ?? '';
      final apiKey = (_prefs.getBool(_hasKeyKey(p)) ?? false)
          ? (await _secrets.read(_apiKeySecret(p)) ?? '')
          : '';
      if (baseUrl.isEmpty && model.isEmpty && apiKey.isEmpty) continue;
      providers[p] = ProviderConfig(baseUrl: baseUrl, model: model, apiKey: apiKey);
    }

    return AppSettings(
      themeMode: themeMode,
      translationMode: translationMode,
      provider: provider,
      providers: providers,
    );
  }

  Future<void> save(AppSettings s) async {
    await _prefs.setString(_kThemeMode, s.themeMode.name);
    await _prefs.setString(_kTranslationMode, s.translationMode.name);
    await _prefs.setString(_kProvider, s.provider.name);

    for (final p in ApiProvider.values) {
      final cfg = s.providers[p] ?? const ProviderConfig();
      await _prefs.setString(_baseUrlKey(p), cfg.baseUrl);
      await _prefs.setString(_modelKey(p), cfg.model);
      if (cfg.apiKey.isEmpty) {
        await _prefs.setBool(_hasKeyKey(p), false);
        await _secrets.delete(_apiKeySecret(p));
      } else {
        await _prefs.setBool(_hasKeyKey(p), true);
        await _secrets.write(_apiKeySecret(p), cfg.apiKey);
      }
    }
  }

  static ApiProvider _providerFromName(String? name) =>
      ApiProvider.values.where((p) => p.name == name).firstOrNull ?? ApiProvider.deepseek;
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
