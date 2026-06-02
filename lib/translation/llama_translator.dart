import 'package:flutter/foundation.dart';
import 'translator.dart';
import 'prompt.dart';

/// 解析内嵌模型绝对路径的函数。
typedef ModelPathResolver = Future<String> Function();

class LlamaTranslator implements Translator {
  final LlamaEngine _engine;
  final ModelPathResolver _modelPath;
  final ValueNotifier<ModelState> _state = ValueNotifier(ModelState.loading);

  LlamaTranslator({
    required LlamaEngine engine,
    required ModelPathResolver modelPath,
  })  : _engine = engine,
        _modelPath = modelPath;

  @override
  ValueListenable<ModelState> get state => _state;

  @override
  Future<void> ensureLoaded() async {
    _state.value = ModelState.loading;
    try {
      final path = await _modelPath();
      await _engine.load(path);
      _state.value = ModelState.ready;
    } catch (_) {
      _state.value = ModelState.error;
    }
  }

  @override
  Stream<String> translate(String text, String from, String to) {
    if (text.trim().isEmpty) return const Stream<String>.empty();
    return _engine.generate(buildTranslationPrompt(text, from, to));
  }

  @override
  void cancel() => _engine.cancel();

  @override
  void dispose() {
    _engine.dispose();
    _state.dispose();
  }
}
