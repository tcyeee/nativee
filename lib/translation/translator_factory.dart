import '../settings/app_settings.dart';
import 'api_translator.dart';
import 'translator.dart';

/// 由设置构造 Translator。当前仅在线后端,走 ApiTranslator。
typedef TranslatorFactory = Translator Function(AppSettings settings);

/// 默认工厂:始终返回在线 ApiTranslator(用户自带 OpenAI 兼容端点)。
Translator defaultTranslatorFactory(AppSettings settings) =>
    ApiTranslator(config: settings.online);
