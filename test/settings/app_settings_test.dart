import 'package:flutter_test/flutter_test.dart';
import 'package:nativee/settings/app_settings.dart';

void main() {
  test('defaults: local backend, empty online config', () {
    const s = AppSettings();
    expect(s.backend, TranslationBackend.local);
    expect(s.online.isComplete, isFalse);
  });

  test('OnlineConfig.isComplete requires all three fields', () {
    expect(const OnlineConfig(baseUrl: 'u', apiKey: 'k', model: 'm').isComplete, isTrue);
    expect(const OnlineConfig(baseUrl: 'u', apiKey: 'k').isComplete, isFalse);
    expect(const OnlineConfig(apiKey: 'k', model: 'm').isComplete, isFalse);
    expect(const OnlineConfig().isComplete, isFalse);
  });

  test('copyWith updates only the given fields', () {
    const s = AppSettings(online: OnlineConfig(baseUrl: 'u', apiKey: 'k', model: 'm'));
    final s2 = s.copyWith(backend: TranslationBackend.online);
    expect(s2.backend, TranslationBackend.online);
    expect(s2.online, s.online);
    final s3 = s.copyWith(online: s.online.copyWith(model: 'm2'));
    expect(s3.online.model, 'm2');
    expect(s3.online.baseUrl, 'u');
  });

  test('value equality', () {
    expect(const AppSettings(online: OnlineConfig(baseUrl: 'u', apiKey: 'k', model: 'm')),
        const AppSettings(online: OnlineConfig(baseUrl: 'u', apiKey: 'k', model: 'm')));
    expect(const AppSettings(backend: TranslationBackend.online),
        isNot(const AppSettings(backend: TranslationBackend.local)));
  });
}
