import 'package:flutter_test/flutter_test.dart';
import 'package:nativee/translation/prompt.dart';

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

  test('zh->en messages: system instruction + user text', () {
    final m = buildTranslationMessages('你好', 'zh', 'en');
    expect(m.first.role, 'system');
    expect(m.first.content, contains('Chinese'));
    expect(m.first.content, contains('English'));
    expect(m.last.role, 'user');
    expect(m.last.content, '你好');
  });

  test('en->zh messages: system instruction + user text', () {
    final m = buildTranslationMessages('Hello', 'en', 'zh');
    expect(m.first.role, 'system');
    expect(m.first.content, contains('中文'));
    expect(m.last.content, 'Hello');
  });

  test('ChatMessage.toJson shape', () {
    expect(const ChatMessage('user', 'hi').toJson(), {'role': 'user', 'content': 'hi'});
  });
}
