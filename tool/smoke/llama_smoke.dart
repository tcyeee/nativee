// ignore_for_file: avoid_print
//
// Make-or-break spike smoke test (throwaway). Proves the prebuilt
// llama_cpp_dart macOS-arm64 dylib loads, the embedded model runs on Metal,
// and tokens stream — WITHOUT any app/pod/bundling.
//
// Run on an Apple Silicon Mac, from the project root:
//   ./scripts/fetch_model.sh                 # downloads the 2 GGUF shards
//   dart run tool/smoke/llama_smoke.dart     # (or: flutter pub run, if dart run complains about Flutter)
//
// Expect: a streamed English translation of the Chinese input, then a tok/s line.

import 'dart:io';
import 'package:llama_cpp_dart/llama_cpp_dart.dart';

void main() async {
  final home = Platform.environment['HOME'];
  // Prebuilt macOS-arm64 dylib shipped inside the pub package (Metal-enabled).
  Llama.libraryPath =
      '$home/.pub-cache/hosted/pub.dev/llama_cpp_dart-0.2.2/bin/MAC_ARM64/libllama.dylib';

  const modelPath =
      'macos/Runner/Resources/qwen2.5-7b-instruct-q4_k_m-00001-of-00002.gguf';
  if (!File(modelPath).existsSync()) {
    stderr.writeln('Model not found at $modelPath — run ./scripts/fetch_model.sh first.');
    exit(1);
  }
  if (!File(Llama.libraryPath!).existsSync()) {
    stderr.writeln('Prebuilt dylib not found at ${Llama.libraryPath}. '
        'Check the llama_cpp_dart version in pubspec.lock and adjust the path.');
    exit(1);
  }

  final contextParams = ContextParams()
    ..nCtx = 1024
    ..nBatch = 512
    ..nPredict = 256;
  final samplerParams = SamplerParams()
    ..temp = 0.3
    ..topP = 0.95;

  print('Loading model on Metal …');
  final loadSw = Stopwatch()..start();
  final llama = Llama(
    modelPath,
    modelParams: ModelParams(),
    contextParams: contextParams,
    samplerParams: samplerParams,
    verbose: true,
  );
  loadSw.stop();
  print('Model loaded in ${loadSw.elapsedMilliseconds} ms. Generating …\n');

  // Qwen2.5 uses the ChatML template.
  llama.setPrompt('''<|im_start|>system
You are a translation engine. Translate the Chinese to natural English. Output only the translation.<|im_end|>
<|im_start|>user
你好,世界。今天天气很好,我想出去散散步,顺便买杯咖啡。<|im_end|>
<|im_start|>assistant
''');

  var tokens = 0;
  final genSw = Stopwatch()..start();
  await for (final token in llama.generateText()) {
    stdout.write(token);
    tokens++;
  }
  genSw.stop();
  stdout.write('\n\n');

  final secs = genSw.elapsedMilliseconds / 1000.0;
  final tps = secs > 0 ? tokens / secs : 0;
  print('--- $tokens tokens in ${genSw.elapsedMilliseconds} ms '
      '(${tps.toStringAsFixed(1)} tok/s) ---');

  llama.dispose();
}
