import 'package:flutter_test/flutter_test.dart';
import 'package:nativee/translation/translator.dart';
import 'package:nativee/translation/llama_cpp_engine.dart';

void main() {
  // Pure-Dart behavior only — real generation needs the native dylib + model +
  // Apple Silicon + Metal, validated manually (see tool/smoke/llama_smoke.dart).
  test('generate before load emits a TranslationException', () {
    final engine = LlamaCppEngine(libraryPath: '/nonexistent/libllama.dylib');
    expect(
      engine.generate('hi'),
      emitsError(isA<TranslationException>()),
    );
  });
}
