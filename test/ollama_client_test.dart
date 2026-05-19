import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:http/http.dart' as http;
import 'package:better_express/ollama_client.dart';

class MockHttpClient extends Mock implements http.Client {}

void main() {
  late MockHttpClient mockHttp;
  late OllamaClient client;

  setUpAll(() {
    registerFallbackValue(Uri.parse('http://localhost'));
  });

  setUp(() {
    mockHttp = MockHttpClient();
    client = OllamaClient(httpClient: mockHttp);
  });

  group('isConnected', () {
    test('returns true when /api/tags responds 200', () async {
      when(() => mockHttp.get(any())).thenAnswer(
        (_) async => http.Response('{"models":[]}', 200),
      );
      expect(await client.isConnected(), true);
    });

    test('returns false on connection error', () async {
      when(() => mockHttp.get(any()))
          .thenThrow(http.ClientException('Connection refused'));
      expect(await client.isConnected(), false);
    });
  });

  group('translate', () {
    test('returns empty string for blank input without calling API', () async {
      final result = await client.translate('   ', 'zh', 'en');
      expect(result, '');
      verifyNever(() => mockHttp.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          ));
    });

    test('returns trimmed response text on success', () async {
      when(() => mockHttp.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          )).thenAnswer((_) async => http.Response(
            '{"model":"qwen2.5:7b","response":"  Hello world  ","done":true}',
            200,
          ));

      final result = await client.translate('你好世界', 'zh', 'en');
      expect(result, 'Hello world');
    });

    test('throws OllamaException with "未找到" when model returns 404', () async {
      when(() => mockHttp.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          )).thenAnswer((_) async => http.Response('', 404));

      expect(
        () => client.translate('hello', 'zh', 'en'),
        throwsA(isA<OllamaException>()
            .having((e) => e.message, 'message', contains('未找到'))),
      );
    });

    test('throws OllamaException with "未连接" on connection error', () async {
      when(() => mockHttp.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          )).thenThrow(http.ClientException('Connection refused'));

      expect(
        () => client.translate('hello', 'zh', 'en'),
        throwsA(isA<OllamaException>()
            .having((e) => e.message, 'message', contains('未连接'))),
      );
    });

    test('uses Chinese→English prompt for zh→en direction', () async {
      String? capturedBody;
      when(() => mockHttp.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          )).thenAnswer((invocation) async {
        capturedBody = invocation.namedArguments[const Symbol('body')] as String;
        return http.Response(
            '{"model":"qwen2.5:7b","response":"Hello","done":true}', 200);
      });

      await client.translate('你好', 'zh', 'en');
      expect(capturedBody, contains('Chinese'));
      expect(capturedBody, contains('English'));
    });

    test('uses English→Chinese prompt for en→zh direction', () async {
      String? capturedBody;
      when(() => mockHttp.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          )).thenAnswer((invocation) async {
        capturedBody = invocation.namedArguments[const Symbol('body')] as String;
        return http.Response(
            '{"model":"qwen2.5:7b","response":"你好","done":true}',
            200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      });

      await client.translate('Hello', 'en', 'zh');
      expect(capturedBody, contains('英文'));
      expect(capturedBody, contains('中文'));
    });
  });
}
