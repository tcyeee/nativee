import 'package:flutter_test/flutter_test.dart';
import 'package:nativee/translation/prompt.dart';

void main() {
  group('detectIsChinese (多数字符为准)', () {
    test('纯中文 -> true', () => expect(detectIsChinese('你好世界'), isTrue));
    test('纯英文 -> false', () => expect(detectIsChinese('Hello world'), isFalse));
    test('中英夹杂偏中 -> true', () => expect(detectIsChinese('今天天气很好 nice'), isTrue));
    test('中英夹杂偏英 -> false', () => expect(detectIsChinese('I think 这 is good'), isFalse));
    test('纯标点/数字 -> false', () => expect(detectIsChinese('123 !!!'), isFalse));
  });

  test('中文路径 prompt 要求 JSON 且含 翻译 字段与原文', () {
    final p = buildTranslationPrompt('你好');
    expect(p, contains('JSON'));
    expect(p, contains('翻译'));
    expect(p, contains('你好'));
  });

  test('英文路径 prompt 要求 JSON 含 翻译/改写/更好的表述 与原文', () {
    final p = buildTranslationPrompt('I goed to school');
    expect(p, contains('JSON'));
    expect(p, contains('翻译'));
    expect(p, contains('改写'));
    expect(p, contains('更好的表述'));
    expect(p, contains('I goed to school'));
  });

  test('中文路径 messages: system 要求 JSON + user 原文', () {
    final m = buildTranslationMessages('你好');
    expect(m.first.role, 'system');
    expect(m.first.content, contains('JSON'));
    expect(m.first.content, contains('翻译'));
    expect(m.last.role, 'user');
    expect(m.last.content, '你好');
  });

  test('英文路径 messages: 雅思 JSON system 指令 + user 原文', () {
    final m = buildTranslationMessages('Hello');
    expect(m.first.role, 'system');
    expect(m.first.content, contains('雅思'));
    expect(m.first.content, contains('JSON'));
    expect(m.first.content, contains('改写'));
    expect(m.first.content, contains('更好的表述'));
    expect(m.last.role, 'user');
    expect(m.last.content, 'Hello');
  });

  test('ChatMessage.toJson shape', () {
    expect(const ChatMessage('user', 'hi').toJson(), {'role': 'user', 'content': 'hi'});
  });
}
