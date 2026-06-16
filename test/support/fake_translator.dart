import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:nativee/translation/translator.dart';

/// 可控翻译替身:手动推 chunk、切换状态,用于 widget 测试。
class FakeTranslator implements Translator {
  final ValueNotifier<ModelState> _state;
  StreamController<String>? _current;
  int cancelCount = 0;
  int translateCount = 0;
  String? lastText;

  FakeTranslator({ModelState initial = ModelState.ready})
      : _state = ValueNotifier(initial);

  @override
  ValueListenable<ModelState> get state => _state;

  void setState(ModelState s) => _state.value = s;

  @override
  Future<void> ensureLoaded() async {}

  @override
  Stream<String> translate(String text) {
    translateCount++;
    lastText = text;
    _current = StreamController<String>();
    return _current!.stream;
  }

  void emit(String chunk) => _current?.add(chunk);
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
