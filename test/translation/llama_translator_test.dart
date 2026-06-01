import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:better_express/translation/translator.dart';
import 'package:better_express/translation/llama_translator.dart';

class FakeLlamaEngine implements LlamaEngine {
  bool failLoad = false;
  bool loaded = false;
  bool cancelled = false;
  final controller = StreamController<String>();

  @override
  Future<void> load(String modelPath) async {
    if (failLoad) throw TranslationException('模型加载失败');
    loaded = true;
  }

  @override
  Stream<String> generate(String prompt) => controller.stream;

  @override
  void cancel() {
    cancelled = true;
    if (!controller.isClosed) controller.close();
  }

  @override
  void dispose() {}
}

void main() {
  late FakeLlamaEngine engine;
  late LlamaTranslator translator;

  setUp(() {
    engine = FakeLlamaEngine();
    translator = LlamaTranslator(engine: engine, modelPath: () async => '/fake/model.gguf');
  });

  test('starts in loading state', () {
    expect(translator.state.value, ModelState.loading);
  });

  test('ensureLoaded -> ready on success', () async {
    await translator.ensureLoaded();
    expect(translator.state.value, ModelState.ready);
    expect(engine.loaded, true);
  });

  test('ensureLoaded -> error when engine load fails', () async {
    engine.failLoad = true;
    await translator.ensureLoaded();
    expect(translator.state.value, ModelState.error);
  });

  test('translate streams engine chunks through', () async {
    await translator.ensureLoaded();
    final chunks = translator.translate('你好', 'zh', 'en').toList();
    engine.controller.add('Hel');
    engine.controller.add('lo');
    await engine.controller.close();
    expect(await chunks, ['Hel', 'lo']);
  });

  test('translate on blank text yields nothing and does not hit engine', () async {
    await translator.ensureLoaded();
    final chunks = await translator.translate('   ', 'zh', 'en').toList();
    expect(chunks, isEmpty);
  });

  test('cancel forwards to engine', () async {
    await translator.ensureLoaded();
    translator.translate('你好', 'zh', 'en').listen((_) {});
    translator.cancel();
    expect(engine.cancelled, true);
  });
}
