import 'dart:async';
import 'package:llama_cpp_dart/llama_cpp_dart.dart';
import 'translator.dart';

/// [LlamaEngine] backed by llama_cpp_dart's isolate-based API. This is the ONLY
/// file that touches the third-party inference library — inference runs in a
/// background isolate, so the UI isolate is never blocked.
class LlamaCppEngine implements LlamaEngine {
  /// Absolute path to the prebuilt llama.cpp dylib (DynamicLibrary.open target).
  final String libraryPath;

  LlamaParent? _parent;

  LlamaCppEngine({required this.libraryPath});

  @override
  Future<void> load(String modelPath) async {
    try {
      Llama.libraryPath = libraryPath;
      final parent = LlamaParent(LlamaLoad(
        path: modelPath,
        modelParams: ModelParams(),
        contextParams: ContextParams()
          ..nCtx = 2048
          ..nBatch = 512
          ..nPredict = 512,
        samplingParams: SamplerParams()
          ..temp = 0.3
          ..topP = 0.95,
      ));
      await parent.init();
      _parent = parent;
    } catch (_) {
      throw TranslationException('模型加载失败');
    }
  }

  @override
  Stream<String> generate(String prompt) {
    final parent = _parent;
    if (parent == null) {
      return Stream<String>.error(TranslationException('模型未就绪'));
    }

    final controller = StreamController<String>();
    String? promptId;
    StreamSubscription<String>? textSub;
    StreamSubscription<CompletionEvent>? compSub;

    void cleanup() {
      textSub?.cancel();
      compSub?.cancel();
    }

    // Tokens for the (single, one-at-a-time) in-flight prompt.
    textSub = parent.stream.listen((token) {
      if (!controller.isClosed) controller.add(token);
    });
    compSub = parent.completions.listen((event) {
      if (promptId == null || event.promptId != promptId) return;
      if (!event.success && !controller.isClosed) {
        controller.addError(
            TranslationException(event.errorDetails ?? '翻译失败,请重试'));
      }
      cleanup();
      if (!controller.isClosed) controller.close();
    });
    controller.onCancel = cleanup;

    parent.sendPrompt(_chatML(prompt)).then((id) {
      promptId = id;
    }).catchError((Object _) {
      if (!controller.isClosed) {
        controller.addError(TranslationException('翻译失败,请重试'));
        controller.close();
      }
      cleanup();
    });

    return controller.stream;
  }

  @override
  void cancel() {
    _parent?.stop();
  }

  @override
  void dispose() {
    _parent?.dispose();
    _parent = null;
  }

  /// Qwen2.5 uses the ChatML template. The incoming [content] is the
  /// translation instruction built by buildTranslationPrompt.
  String _chatML(String content) =>
      '<|im_start|>system\n'
      'You are a professional translation engine. Output only the translation, '
      'no explanations.<|im_end|>\n'
      '<|im_start|>user\n$content<|im_end|>\n'
      '<|im_start|>assistant\n';
}
