import 'package:flutter_test/flutter_test.dart';
import 'package:better_express/translation/prompt.dart';

void main() {
  test('zh->en prompt mentions Chinese and English and includes text', () {
    final p = buildTranslationPrompt('你好', 'zh', 'en');
    expect(p, contains('Chinese'));
    expect(p, contains('English'));
    expect(p, contains('你好'));
  });

  test('en->zh prompt mentions 英文/中文 and includes text', () {
    final p = buildTranslationPrompt('Hello', 'en', 'zh');
    expect(p, contains('英文'));
    expect(p, contains('中文'));
    expect(p, contains('Hello'));
  });
}
