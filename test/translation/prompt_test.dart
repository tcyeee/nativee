import 'package:flutter_test/flutter_test.dart';
import 'package:nativee/translation/prompt.dart';
import 'package:nativee/translation/translator.dart';

void main() {
  group('detectIsChinese (多数字符为准)', () {
    test('纯中文 -> true', () => expect(detectIsChinese('你好世界'), isTrue));
    test('纯英文 -> false', () => expect(detectIsChinese('Hello world'), isFalse));
    test('中英夹杂偏中 -> true', () => expect(detectIsChinese('今天天气很好 nice'), isTrue));
    test('中英夹杂偏英 -> false', () => expect(detectIsChinese('I think 这 is good'), isFalse));
    test('纯标点/数字 -> false', () => expect(detectIsChinese('123 !!!'), isFalse));
  });

  group('翻译模式:纯翻译,方向由语言自动判断', () {
    test('中文输入 -> 译为英文的指令(不走雅思)', () {
      final m = buildTranslationMessages('你好', TranslationMode.translate);
      expect(m.first.role, 'system');
      expect(m.first.content, contains('JSON'));
      expect(m.first.content, contains('翻译'));
      expect(m.first.content, contains('to English'));
      expect(m.first.content, isNot(contains('雅思')));
      expect(m.last.role, 'user');
      expect(m.last.content, '你好');
    });

    test('英文输入 -> 译为中文的指令(不走雅思/改写)', () {
      final m = buildTranslationMessages('Hello', TranslationMode.translate);
      expect(m.first.content, contains('JSON'));
      expect(m.first.content, contains('翻译'));
      expect(m.first.content, contains('to Chinese'));
      expect(m.first.content, isNot(contains('雅思')));
      expect(m.first.content, isNot(contains('改写')));
      expect(m.last.content, 'Hello');
    });
  });

  group('IELTS 模式:恒走雅思优化(模式取代自动判断)', () {
    test('英文输入 -> 雅思 JSON 指令(含 改写/更好的表述)', () {
      final m = buildTranslationMessages('Hello', TranslationMode.ielts);
      expect(m.first.role, 'system');
      expect(m.first.content, contains('雅思'));
      expect(m.first.content, contains('JSON'));
      expect(m.first.content, contains('改写'));
      expect(m.first.content, contains('更好的表述'));
      expect(m.last.content, 'Hello');
    });

    test('即使输入中文也走雅思', () {
      final m = buildTranslationMessages('你好', TranslationMode.ielts);
      expect(m.first.content, contains('雅思'));
    });

    test('schema 字段顺序:更好的表述 在 改写、翻译 之前(便于先渲染)', () {
      final content =
          buildTranslationMessages('Hello', TranslationMode.ielts).first.content;
      final better = content.indexOf('"更好的表述"');
      final rewrite = content.indexOf('"改写"');
      final trans = content.indexOf('"翻译"');
      expect(better, greaterThanOrEqualTo(0));
      expect(better, lessThan(rewrite));
      expect(rewrite, lessThan(trans));
    });
  });

  test('buildTranslationPrompt 把指令与原文拼接,按模式取指令', () {
    final zh = buildTranslationPrompt('你好', TranslationMode.translate);
    expect(zh, contains('JSON'));
    expect(zh, contains('翻译'));
    expect(zh, contains('你好'));

    final ielts = buildTranslationPrompt('I goed to school', TranslationMode.ielts);
    expect(ielts, contains('改写'));
    expect(ielts, contains('更好的表述'));
    expect(ielts, contains('I goed to school'));
  });

  test('ChatMessage.toJson shape', () {
    expect(const ChatMessage('user', 'hi').toJson(), {'role': 'user', 'content': 'hi'});
  });
}
