import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:nativee/translation/translator.dart';

/// 可控翻译替身:手动推 result、切换状态,用于 widget 测试。
class FakeTranslator implements Translator {
  final ValueNotifier<ModelState> _state;
  StreamController<TranslationResult>? _current;
  int cancelCount = 0;
  int translateCount = 0;
  String? lastText;
  TranslationMode? lastMode;

  FakeTranslator({ModelState initial = ModelState.ready})
      : _state = ValueNotifier(initial);

  @override
  ValueListenable<ModelState> get state => _state;

  void setState(ModelState s) => _state.value = s;

  @override
  Future<void> ensureLoaded() async {}

  @override
  Stream<TranslationResult> translate(String text, {required TranslationMode mode}) {
    translateCount++;
    lastText = text;
    lastMode = mode;
    _current = StreamController<TranslationResult>();
    return _current!.stream;
  }

  void emit(TranslationResult result) => _current?.add(result);
  void finish() => _current?.close();
  void fail(String message) => _current?.addError(TranslationException(message));

  @override
  void cancel() {
    cancelCount++;
    _current?.close();
  }

  @override
  void dispose() => _state.dispose();
}
