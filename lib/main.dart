import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'translation/translator.dart';
import 'translation/llama_translator.dart';
import 'translation/llama_cpp_engine.dart';
import 'translation/model_locator.dart';
import 'translation_page.dart';

void main() {
  // DEV: load the prebuilt Metal dylib straight from the pub cache — the exact
  // lib the smoke test proved. For release we'll embed it in the app bundle.
  final home = Platform.environment['HOME'] ?? '';
  final dylib =
      '$home/.pub-cache/hosted/pub.dev/llama_cpp_dart-0.2.2/bin/MAC_ARM64/libllama.dylib';

  // DEV: `--dart-define=MODEL_PATH=/abs/path/to/shard1.gguf` runs without
  // bundling the 4.7 GB model. Falls back to the bundled-resource locator.
  const modelOverride = String.fromEnvironment('MODEL_PATH');
  final ModelPathResolver modelPath =
      modelOverride.isNotEmpty ? (() async => modelOverride) : resolveModelPath;

  final translator = LlamaTranslator(
    engine: LlamaCppEngine(libraryPath: dylib),
    modelPath: modelPath,
  );
  runApp(NativeeApp(translator: translator));
}

class NativeeApp extends StatelessWidget {
  final Translator? translator;
  const NativeeApp({super.key, this.translator});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nativee',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF1e1e2e),
        colorScheme: const ColorScheme.dark(
          surface: Color(0xFF181825),
          primary: Color(0xFF89b4fa),
        ),
      ),
      home: TranslationPage(translator: translator),
    );
  }
}
