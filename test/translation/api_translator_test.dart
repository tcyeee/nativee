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
  test('streams content deltas parsed from SSE', () async {
    final client = MockClient.streaming((req, body) async => _sse([
          '{"choices":[{"delta":{"content":"Hel"}}]}',
          '{"choices":[{"delta":{"content":"lo"}}]}',
          '[DONE]',
        ]));
    final t = ApiTranslator(config: _cfg, client: client);
    expect(await t.translate('你好', 'zh', 'en').toList(), ['Hel', 'lo']);
  });

  test('builds correct request (url, auth, body)', () async {
    late http.BaseRequest captured;
    late String capturedBody;
    final client = MockClient.streaming((req, body) async {
      captured = req;
      capturedBody = await body.bytesToString();
      return _sse(['[DONE]']);
    });
    await ApiTranslator(config: _cfg, client: client).translate('你好', 'zh', 'en').toList();
    expect(captured.url.toString(), 'https://api.test/v1/chat/completions');
    expect(captured.headers['Authorization'], 'Bearer sk-abc');
    final json = jsonDecode(capturedBody) as Map<String, dynamic>;
    expect(json['model'], 'm1');
    expect(json['stream'], true);
    expect(json['messages'], isA<List<dynamic>>());
  });

  test('non-200 surfaces TranslationException', () {
    final client = MockClient.streaming(
        (req, body) async => http.StreamedResponse(Stream.value(utf8.encode('{"error":1}')), 401));
    final t = ApiTranslator(config: _cfg, client: client);
    expect(t.translate('你好', 'zh', 'en'), emitsError(isA<TranslationException>()));
  });

  test('blank text yields nothing', () async {
    final t = ApiTranslator(config: _cfg, client: MockClient.streaming((r, b) async => _sse(['[DONE]'])));
    expect(await t.translate('   ', 'zh', 'en').toList(), isEmpty);
  });

  test('incomplete config: ensureLoaded -> error, translate -> error', () async {
    final t = ApiTranslator(config: const OnlineConfig());
    await t.ensureLoaded();
    expect(t.state.value, ModelState.error);
    expect(t.translate('你好', 'zh', 'en'), emitsError(isA<TranslationException>()));
  });

  test('complete config: ensureLoaded -> ready', () async {
    final t = ApiTranslator(config: _cfg);
    await t.ensureLoaded();
    expect(t.state.value, ModelState.ready);
  });

  test('cancel stops delivering further deltas', () async {
    final body = StreamController<List<int>>();
    final client = MockClient.streaming((req, b) async => http.StreamedResponse(body.stream, 200));
    final t = ApiTranslator(config: _cfg, client: client);
    final got = <String>[];
    t.translate('你好', 'zh', 'en').listen(got.add);
    body.add(utf8.encode('data: {"choices":[{"delta":{"content":"Hi"}}]}\n\n'));
    await pumpEventQueue();
    t.cancel();
    body.add(utf8.encode('data: {"choices":[{"delta":{"content":"more"}}]}\n\n'));
    await pumpEventQueue();
    expect(got, ['Hi']);
  });

  test('apiErrorMessage maps statuses', () {
    expect(apiErrorMessage(401), contains('Key'));
    expect(apiErrorMessage(404), contains('模型'));
    expect(apiErrorMessage(500), contains('500'));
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
