import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:better_express/translation/translator.dart';
import 'package:better_express/translation/model_locator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('nativee/model');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('returns path from platform channel', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'modelPath') return '/Applications/Nativee.app/Contents/Resources/model.gguf';
      return null;
    });
    expect(await resolveModelPath(), '/Applications/Nativee.app/Contents/Resources/model.gguf');
  });

  test('throws TranslationException when path is null', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    expect(resolveModelPath, throwsA(isA<TranslationException>()));
  });
}
