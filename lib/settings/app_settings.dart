import 'package:flutter/material.dart' show ThemeMode;
import '../translation/translator.dart' show TranslationMode;

/// 在线 API 供应商。custom 表示用户手填 Base URL/模型。
enum ApiProvider { deepseek, openai, custom }

/// 供应商预设:固定 Base URL + 内置模型列表(拉取失败时回退用)。
class ProviderPreset {
  final String label;
  final String baseUrl;
  final List<String> models;
  const ProviderPreset({required this.label, required this.baseUrl, required this.models});
}

/// 各供应商的预设表。custom 无预设,全部由用户填写。
const Map<ApiProvider, ProviderPreset> kProviderPresets = {
  ApiProvider.deepseek: ProviderPreset(
    label: 'DeepSeek',
    baseUrl: 'https://api.deepseek.com',
    models: ['deepseek-chat', 'deepseek-reasoner'],
  ),
  ApiProvider.openai: ProviderPreset(
    label: 'OpenAI',
    baseUrl: 'https://api.openai.com/v1',
    models: ['gpt-4o', 'gpt-4o-mini'],
  ),
  ApiProvider.custom: ProviderPreset(
    label: '自定义',
    baseUrl: '',
    models: [],
  ),
};

/// 单个供应商各自保存的配置:密钥、模型;baseUrl 仅 custom 使用。
/// 每个供应商独立存储,切换时无需重新填写。
class ProviderConfig {
  final String apiKey;
  final String model;
  final String baseUrl;

  const ProviderConfig({this.apiKey = '', this.model = '', this.baseUrl = ''});

  ProviderConfig copyWith({String? apiKey, String? model, String? baseUrl}) => ProviderConfig(
        apiKey: apiKey ?? this.apiKey,
        model: model ?? this.model,
        baseUrl: baseUrl ?? this.baseUrl,
      );

  @override
  bool operator ==(Object other) =>
      other is ProviderConfig &&
      other.apiKey == apiKey &&
      other.model == model &&
      other.baseUrl == baseUrl;

  @override
  int get hashCode => Object.hash(apiKey, model, baseUrl);
}

/// 已解析的在线配置:供 ApiTranslator / 连接测试消费的最终 baseUrl+apiKey+model。
class OnlineConfig {
  final String baseUrl;
  final String apiKey;
  final String model;

  const OnlineConfig({this.baseUrl = '', this.apiKey = '', this.model = ''});

  bool get isComplete => baseUrl.isNotEmpty && apiKey.isNotEmpty && model.isNotEmpty;

  OnlineConfig copyWith({String? baseUrl, String? apiKey, String? model}) => OnlineConfig(
        baseUrl: baseUrl ?? this.baseUrl,
        apiKey: apiKey ?? this.apiKey,
        model: model ?? this.model,
      );

  @override
  bool operator ==(Object other) =>
      other is OnlineConfig &&
      other.baseUrl == baseUrl &&
      other.apiKey == apiKey &&
      other.model == model;

  @override
  int get hashCode => Object.hash(baseUrl, apiKey, model);
}

/// App 设置:主题模式 + 翻译意图模式 + 当前供应商 + 各供应商配置。
class AppSettings {
  final ThemeMode themeMode;
  final TranslationMode translationMode;
  final ApiProvider provider;
  final Map<ApiProvider, ProviderConfig> providers;

  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.translationMode = TranslationMode.translate,
    this.provider = ApiProvider.deepseek,
    this.providers = const {},
  });

  /// 测试 / 内部便捷构造:直接给定某供应商的在线配置。
  factory AppSettings.online({
    ThemeMode themeMode = ThemeMode.system,
    ApiProvider provider = ApiProvider.custom,
    String baseUrl = '',
    String apiKey = '',
    String model = '',
  }) =>
      AppSettings(
        themeMode: themeMode,
        provider: provider,
        providers: {provider: ProviderConfig(baseUrl: baseUrl, apiKey: apiKey, model: model)},
      );

  /// 当前供应商保存的配置(未配置则为空)。
  ProviderConfig get currentProvider => providers[provider] ?? const ProviderConfig();

  /// 当前供应商对应的 Base URL:预设用固定值,custom 用用户填写值。
  String get currentBaseUrl =>
      provider == ApiProvider.custom ? currentProvider.baseUrl : kProviderPresets[provider]!.baseUrl;

  /// 解析出供 Translator 使用的在线配置。
  OnlineConfig get online {
    final cfg = currentProvider;
    return OnlineConfig(baseUrl: currentBaseUrl, apiKey: cfg.apiKey, model: cfg.model);
  }

  AppSettings copyWith({
    ThemeMode? themeMode,
    TranslationMode? translationMode,
    ApiProvider? provider,
    Map<ApiProvider, ProviderConfig>? providers,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        translationMode: translationMode ?? this.translationMode,
        provider: provider ?? this.provider,
        providers: providers ?? this.providers,
      );

  /// 返回更新了某个供应商配置后的新设置(其余供应商不变)。
  AppSettings withProvider(ApiProvider p, ProviderConfig cfg) =>
      copyWith(providers: {...providers, p: cfg});

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.themeMode == themeMode &&
      other.translationMode == translationMode &&
      other.provider == provider &&
      _providersEqual(other.providers, providers);

  @override
  int get hashCode => Object.hash(
        themeMode,
        translationMode,
        provider,
        Object.hashAllUnordered(providers.entries.map((e) => Object.hash(e.key, e.value))),
      );

  static bool _providersEqual(
      Map<ApiProvider, ProviderConfig> a, Map<ApiProvider, ProviderConfig> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }
}
