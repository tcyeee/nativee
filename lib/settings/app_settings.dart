/// 翻译后端类型。
enum TranslationBackend { local, online }

/// 在线 OpenAI 兼容服务配置。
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

/// App 设置:当前后端 + 在线配置。
class AppSettings {
  final TranslationBackend backend;
  final OnlineConfig online;

  const AppSettings({
    this.backend = TranslationBackend.local,
    this.online = const OnlineConfig(),
  });

  AppSettings copyWith({TranslationBackend? backend, OnlineConfig? online}) => AppSettings(
        backend: backend ?? this.backend,
        online: online ?? this.online,
      );

  @override
  bool operator ==(Object other) =>
      other is AppSettings && other.backend == backend && other.online == online;

  @override
  int get hashCode => Object.hash(backend, online);
}
