import 'package:flutter_test/flutter_test.dart';
import 'package:nativee/settings/app_settings.dart';
import 'package:nativee/translation/api_translator.dart';
import 'package:nativee/translation/translator_factory.dart';

void main() {
  test('factory builds an ApiTranslator', () {
    final t = defaultTranslatorFactory(AppSettings.online(
        provider: ApiProvider.custom, baseUrl: 'u', apiKey: 'k', model: 'm'));
    expect(t, isA<ApiTranslator>());
    t.dispose();
  });
}
