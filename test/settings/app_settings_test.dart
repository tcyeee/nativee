import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:nativee/settings/app_settings.dart';
import 'package:nativee/translation/translator.dart';

void main() {
  test('defaults: empty online config', () {
    const s = AppSettings();
    expect(s.online.isComplete, isFalse);
  });

  test('OnlineConfig.isComplete requires all three fields', () {
    expect(const OnlineConfig(baseUrl: 'u', apiKey: 'k', model: 'm').isComplete, isTrue);
    expect(const OnlineConfig(baseUrl: 'u', apiKey: 'k').isComplete, isFalse);
    expect(const OnlineConfig(apiKey: 'k', model: 'm').isComplete, isFalse);
    expect(const OnlineConfig().isComplete, isFalse);
  });

  test('copyWith updates only the given fields', () {
    final s = AppSettings.online(baseUrl: 'u', apiKey: 'k', model: 'm');
    final s2 = s.copyWith(themeMode: ThemeMode.dark);
    expect(s2.themeMode, ThemeMode.dark);
    expect(s2.online, s.online);
    final s3 = s.withProvider(s.provider, s.currentProvider.copyWith(model: 'm2'));
    expect(s3.online.model, 'm2');
    expect(s3.online.baseUrl, 'u');
  });

  test('custom provider resolves online config from its stored fields', () {
    final s = AppSettings.online(
        provider: ApiProvider.custom, baseUrl: 'u', apiKey: 'k', model: 'm');
    expect(s.online.isComplete, isTrue);
    expect(s.online.baseUrl, 'u');
  });

  test('preset provider resolves base URL from the preset table', () {
    final s = AppSettings.online(provider: ApiProvider.deepseek, apiKey: 'sk', model: 'deepseek-chat');
    expect(s.online.baseUrl, kProviderPresets[ApiProvider.deepseek]!.baseUrl);
    expect(s.online.isComplete, isTrue);
  });

  test('per-provider configs are stored independently', () {
    final s = const AppSettings()
        .withProvider(ApiProvider.deepseek, const ProviderConfig(apiKey: 'sk-ds', model: 'deepseek-chat'))
        .withProvider(ApiProvider.openai, const ProviderConfig(apiKey: 'sk-oa', model: 'gpt-4o'));
    expect(s.providers[ApiProvider.deepseek]!.apiKey, 'sk-ds');
    expect(s.providers[ApiProvider.openai]!.apiKey, 'sk-oa');
  });

  test('value equality', () {
    expect(AppSettings.online(baseUrl: 'u', apiKey: 'k', model: 'm'),
        AppSettings.online(baseUrl: 'u', apiKey: 'k', model: 'm'));
    expect(const AppSettings(provider: ApiProvider.deepseek),
        isNot(const AppSettings(provider: ApiProvider.openai)));
    expect(const AppSettings(themeMode: ThemeMode.light),
        isNot(const AppSettings(themeMode: ThemeMode.dark)));
  });

  test('translationMode defaults to translate, round-trips via copyWith, affects ==', () {
    expect(const AppSettings().translationMode, TranslationMode.translate);
    final s = const AppSettings().copyWith(translationMode: TranslationMode.ielts);
    expect(s.translationMode, TranslationMode.ielts);
    expect(const AppSettings(translationMode: TranslationMode.translate),
        isNot(const AppSettings(translationMode: TranslationMode.ielts)));
  });
}
