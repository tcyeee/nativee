import 'package:flutter_test/flutter_test.dart';
import 'package:nativee/settings/app_settings.dart';
import 'package:nativee/translation/translator.dart';
import 'package:nativee/translation/api_translator.dart';
import 'package:nativee/translation/translator_factory.dart';

void main() {
  test('online backend builds an ApiTranslator', () {
    final t = defaultTranslatorFactory(const AppSettings(
      backend: TranslationBackend.online,
      online: OnlineConfig(baseUrl: 'u', apiKey: 'k', model: 'm'),
    ));
    expect(t, isA<ApiTranslator>());
    t.dispose();
  });

  test('local backend builds a Translator', () {
    final t = defaultTranslatorFactory(const AppSettings(backend: TranslationBackend.local));
    expect(t, isA<Translator>());
    t.dispose();
  });

  test('UnavailableTranslator: error state, translate errors', () {
    final t = UnavailableTranslator('尚未接入');
    expect(t.state.value, ModelState.error);
    expect(t.translate('x', 'zh', 'en'), emitsError(isA<TranslationException>()));
    t.dispose();
  });
}
