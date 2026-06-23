import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nativee/settings/app_settings.dart';
import 'package:nativee/translation/translator.dart';
import 'package:nativee/translation/api_translator.dart';

const _cfg = OnlineConfig(baseUrl: 'https://api.test/v1', apiKey: 'sk-abc', model: 'm1');

http.StreamedResponse _sse(List<String> dataLines, {int status = 200}) {
  final text = dataLines.map((d) => 'data: $d\n\n').join();
  return http.StreamedResponse(Stream.value(utf8.encode(text)), status);
}

void main() {
  test('parses JSON 翻译 from streamed SSE content', () async {
    final client = MockClient.streaming((req, body) async => _sse([
          '{"choices":[{"delta":{"content":"{\\"翻译\\": \\"He"}}]}',
          '{"choices":[{"delta":{"content":"llo\\"}"}}]}',
          '[DONE]',
        ]));
    final t = ApiTranslator(config: _cfg, client: client);
    final results = await t.translate('你好').toList();
    expect(results, hasLength(1));
    expect(results.first.translation, 'Hello');
  });

  test('parses 翻译/改写[分段]/更好的表述 and usage tokens', () async {
    const content =
        '{\\"翻译\\":\\"我去上学\\",'
        '\\"改写\\":[{\\"t\\":\\"I \\"},{\\"o\\":\\"go\\",\\"n\\":\\"went\\",\\"s\\":\\"用过去式\\"},{\\"t\\":\\" to school\\"}],'
        '\\"更好的表述\\":\\"I walked to school.\\"}';
    final client = MockClient.streaming((req, body) async => _sse([
          '{"choices":[{"delta":{"content":"$content"}}]}',
          '{"choices":[],"usage":{"prompt_tokens":12,"completion_tokens":8,"total_tokens":20}}',
          '[DONE]',
        ]));
    final t = ApiTranslator(config: _cfg, client: client);
    final r = (await t.translate('I go to school').toList()).single;
    expect(r.translation, '我去上学');
    expect(r.betterPhrasing, 'I walked to school.');
    expect(r.rewriteSegments, hasLength(3));
    expect(r.rewriteSegments![0].isEdit, isFalse);
    expect(r.rewriteSegments![0].text, 'I ');
    expect(r.rewriteSegments![1].isEdit, isTrue);
    expect(r.rewriteSegments![1].original, 'go');
    expect(r.rewriteSegments![1].replacement, 'went');
    expect(r.rewriteSegments![1].note, '用过去式');
    expect(r.usage?.totalTokens, 20);
  });

  test('改写 为普通字符串时 rewriteSegments 为 null,不抛异常', () async {
    final client = MockClient.streaming((req, body) async => _sse([
          '{"choices":[{"delta":{"content":"{\\"翻译\\":\\"我去上学\\",\\"改写\\":\\"I went\\"}"}}]}',
          '[DONE]',
        ]));
    final t = ApiTranslator(config: _cfg, client: client);
    final r = (await t.translate('I go to school').toList()).single;
    expect(r.translation, '我去上学');
    expect(r.rewriteSegments, isNull);
    expect(r.betterPhrasing, isNull);
  });

  test('non-JSON output falls back to raw text as translation', () async {
    final client = MockClient.streaming((req, body) async => _sse([
          '{"choices":[{"delta":{"content":"just plain text"}}]}',
          '[DONE]',
        ]));
    final t = ApiTranslator(config: _cfg, client: client);
    final r = (await t.translate('你好').toList()).single;
    expect(r.translation, 'just plain text');
    expect(r.rewriteSegments, isNull);
  });

  test('strips ```json fences and trailing remark before parsing', () async {
    final client = MockClient.streaming((req, body) async => _sse([
          '{"choices":[{"delta":{"content":"```json\\n{\\"翻译\\": \\"Hello\\"}\\n```\\n好的"}}]}',
          '[DONE]',
        ]));
    final t = ApiTranslator(config: _cfg, client: client);
    final r = (await t.translate('你好').toList()).single;
    expect(r.translation, 'Hello');
  });

  test('malformed JSON inside fences: fallback strips the fence markers', () async {
    final client = MockClient.streaming((req, body) async => _sse([
          '{"choices":[{"delta":{"content":"```json\\n{bad json}\\n```"}}]}',
          '[DONE]',
        ]));
    final t = ApiTranslator(config: _cfg, client: client);
    final r = (await t.translate('你好').toList()).single;
    expect(r.translation, '{bad json}');
    expect(r.translation, isNot(contains('```')));
  });

  test('builds correct request (url, auth, body)', () async {
    late http.BaseRequest captured;
    late String capturedBody;
    final client = MockClient.streaming((req, body) async {
      captured = req;
      capturedBody = await body.bytesToString();
      return _sse(['[DONE]']);
    });
    await ApiTranslator(config: _cfg, client: client).translate('你好').toList();
    expect(captured.url.toString(), 'https://api.test/v1/chat/completions');
    expect(captured.headers['Authorization'], 'Bearer sk-abc');
    final json = jsonDecode(capturedBody) as Map<String, dynamic>;
    expect(json['model'], 'm1');
    expect(json['stream'], true);
    expect(json['stream_options'], {'include_usage': true});
    expect(json['messages'], isA<List<dynamic>>());
  });

  test('non-200 surfaces TranslationException', () {
    final client = MockClient.streaming(
        (req, body) async => http.StreamedResponse(Stream.value(utf8.encode('{"error":1}')), 401));
    final t = ApiTranslator(config: _cfg, client: client);
    expect(t.translate('你好'), emitsError(isA<TranslationException>()));
  });

  test('blank text yields nothing', () async {
    final t = ApiTranslator(config: _cfg, client: MockClient.streaming((r, b) async => _sse(['[DONE]'])));
    expect(await t.translate('   ').toList(), isEmpty);
  });

  test('incomplete config: ensureLoaded -> error, translate -> error', () async {
    final t = ApiTranslator(config: const OnlineConfig());
    await t.ensureLoaded();
    expect(t.state.value, ModelState.error);
    expect(t.translate('你好'), emitsError(isA<TranslationException>()));
  });

  test('complete config: ensureLoaded -> ready', () async {
    final t = ApiTranslator(config: _cfg);
    await t.ensureLoaded();
    expect(t.state.value, ModelState.ready);
  });

  test('cancel before done emits no result', () async {
    final body = StreamController<List<int>>();
    final client = MockClient.streaming((req, b) async => http.StreamedResponse(body.stream, 200));
    final t = ApiTranslator(config: _cfg, client: client);
    final got = <TranslationResult>[];
    t.translate('你好').listen(got.add);
    body.add(utf8.encode('data: {"choices":[{"delta":{"content":"{\\"翻译\\":\\"Hi"}}]}\n\n'));
    await pumpEventQueue();
    t.cancel();
    body.add(utf8.encode('data: {"choices":[{"delta":{"content":"\\"}"}}]}\n\n'));
    await body.close();
    await pumpEventQueue();
    expect(got, isEmpty);
  });

  test('apiErrorMessage maps statuses', () {
    expect(apiErrorMessage(401), contains('Key'));
    expect(apiErrorMessage(404), contains('模型'));
    expect(apiErrorMessage(500), contains('500'));
  });

  test('fetchOnlineModels: parses ids, hits /models with auth', () async {
    late Uri url;
    final client = MockClient((req) async {
      url = req.url;
      return http.Response('{"data":[{"id":"deepseek-chat"},{"id":"deepseek-reasoner"}]}', 200,
          headers: {'content-type': 'application/json'});
    });
    final models = await fetchOnlineModels(_cfg, client: client);
    expect(models, ['deepseek-chat', 'deepseek-reasoner']);
    expect(url.toString(), 'https://api.test/v1/models');
  });

  test('fetchOnlineModels: non-200 / network error -> empty (caller falls back)', () async {
    expect(await fetchOnlineModels(_cfg, client: MockClient((r) async => http.Response('{}', 500))),
        isEmpty);
    expect(await fetchOnlineModels(_cfg, client: MockClient((r) async => throw Exception('boom'))),
        isEmpty);
  });

  test('fetchOnlineModels: missing baseUrl/apiKey -> empty without a request', () async {
    var called = false;
    final client = MockClient((r) async {
      called = true;
      return http.Response('{}', 200);
    });
    expect(await fetchOnlineModels(const OnlineConfig(apiKey: 'k'), client: client), isEmpty);
    expect(called, isFalse);
  });

  test('testOnlineConnection: 200 ok, 401 not ok', () async {
    final ok = await testOnlineConnection(_cfg,
        client: MockClient((req) async => http.Response('{}', 200)));
    expect(ok.ok, isTrue);
    final bad = await testOnlineConnection(_cfg,
        client: MockClient((req) async => http.Response('{}', 401)));
    expect(bad.ok, isFalse);
  });
}
