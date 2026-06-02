import 'package:flutter/foundation.dart';
import '../settings/app_settings.dart';
import 'api_translator.dart';
import 'translator.dart';

/// 由设置构造对应后端的 Translator。
typedef TranslatorFactory = Translator Function(AppSettings settings);

/// 默认工厂:本地走占位(FllamaEngine 尚未接入),在线走 ApiTranslator。
Translator defaultTranslatorFactory(AppSettings settings) {
  switch (settings.backend) {
    case TranslationBackend.local:
      return buildLocalTranslator();
    case TranslationBackend.online:
      return ApiTranslator(config: settings.online);
  }
}

/// 本地后端构造点。FllamaEngine 接入后在此返回 LlamaTranslator。
Translator buildLocalTranslator() => UnavailableTranslator('推理引擎尚未接入');

/// 占位 Translator:状态恒为 error,翻译即报错。
class UnavailableTranslator implements Translator {
  final String _message;
  final ValueNotifier<ModelState> _state = ValueNotifier(ModelState.error);

  UnavailableTranslator(this._message);

  @override
  ValueListenable<ModelState> get state => _state;
  @override
  Future<void> ensureLoaded() async {}
  @override
  Stream<String> translate(String text, String from, String to) =>
      Stream<String>.error(TranslationException(_message));
  @override
  void cancel() {}
  @override
  void dispose() => _state.dispose();
}
