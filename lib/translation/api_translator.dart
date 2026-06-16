import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../settings/app_settings.dart';
import 'prompt.dart';
import 'translator.dart';

/// 唯一触碰 HTTP 的 Translator 实现:OpenAI 兼容 /chat/completions + SSE 流式。
class ApiTranslator implements Translator {
  final OnlineConfig _config;
  final http.Client _client;
  final bool _ownsClient;
  final ValueNotifier<ModelState> _state = ValueNotifier(ModelState.loading);

  StreamSubscription<String>? _sub;
  StreamController<String>? _out;

  ApiTranslator({required OnlineConfig config, http.Client? client})
      : _config = config,
        _client = client ?? http.Client(),
        _ownsClient = client == null;

  @override
  ValueListenable<ModelState> get state => _state;

  @override
  Future<void> ensureLoaded() async {
    _state.value = _config.isComplete ? ModelState.ready : ModelState.error;
  }

  @override
  Stream<String> translate(String text) {
    if (text.trim().isEmpty) return const Stream<String>.empty();
    if (!_config.isComplete) {
      return Stream<String>.error(TranslationException('请在设置中配置在线 API'));
    }
    _cleanup();
    final out = StreamController<String>();
    _out = out;
    _send(text, out);
    return out.stream;
  }

  Future<void> _send(String text, StreamController<String> out) async {
    http.StreamedResponse resp;
    try {
      final req = http.Request('POST', Uri.parse('${_config.baseUrl}/chat/completions'))
        ..headers['Authorization'] = 'Bearer ${_config.apiKey}'
        ..headers['Content-Type'] = 'application/json'
        ..headers['Accept'] = 'text/event-stream'
        ..body = jsonEncode({
          'model': _config.model,
          'messages': [for (final m in buildTranslationMessages(text)) m.toJson()],
          'stream': true,
        });
      resp = await _client.send(req);
    } catch (_) {
      _fail(out, '网络错误,请检查连接');
      return;
    }

    if (resp.statusCode != 200) {
      try {
        await resp.stream.drain<void>();
      } catch (_) {}
      _fail(out, apiErrorMessage(resp.statusCode));
      return;
    }

    _sub = resp.stream.transform(utf8.decoder).transform(const LineSplitter()).listen(
      (line) {
        if (_out != out || out.isClosed) return;
        final delta = _contentDelta(line);
        if (delta != null) out.add(delta);
      },
      onError: (Object _) {
        _sub = null;
        _fail(out, '网络错误,请检查连接');
      },
      onDone: () {
        _sub = null;
        if (_out == out && !out.isClosed) out.close();
      },
      cancelOnError: true,
    );
  }

  void _fail(StreamController<String> out, String message) {
    if (_out == out && !out.isClosed) {
      out.addError(TranslationException(message));
      out.close();
    }
  }

  static String? _contentDelta(String line) {
    if (!line.startsWith('data:')) return null;
    final data = line.substring(5).trim();
    if (data.isEmpty || data == '[DONE]') return null;
    try {
      final json = jsonDecode(data) as Map<String, dynamic>;
      final choices = json['choices'] as List<dynamic>?;
      if (choices == null || choices.isEmpty) return null;
      final delta = (choices.first as Map<String, dynamic>)['delta'] as Map<String, dynamic>?;
      return delta?['content'] as String?;
    } catch (_) {
      return null; // 容忍心跳/注释/非 JSON 行
    }
  }

  void _cleanup() {
    _sub?.cancel();
    _sub = null;
    final out = _out;
    _out = null;
    if (out != null && !out.isClosed) out.close();
  }

  @override
  void cancel() => _cleanup();

  @override
  void dispose() {
    _cleanup();
    if (_ownsClient) _client.close();
    _state.dispose();
  }
}

/// HTTP 状态码 → 可读错误文案。
String apiErrorMessage(int status) {
  switch (status) {
    case 401:
    case 403:
      return 'API Key 无效或无权限';
    case 400:
    case 404:
      return '模型名或请求有误';
    default:
      return '在线翻译失败(HTTP $status)';
  }
}

/// 拉取供应商的可用模型列表(OpenAI 兼容 `GET /models`)。
/// 失败(网络错误 / 非 200 / 格式异常)一律返回空列表,由调用方回退到内置预设。
Future<List<String>> fetchOnlineModels(
  OnlineConfig config, {
  http.Client? client,
}) async {
  if (config.baseUrl.isEmpty || config.apiKey.isEmpty) return const [];
  final c = client ?? http.Client();
  try {
    final resp = await c.get(
      Uri.parse('${config.baseUrl}/models'),
      headers: {'Authorization': 'Bearer ${config.apiKey}'},
    );
    if (resp.statusCode != 200) return const [];
    final json = jsonDecode(resp.body) as Map<String, dynamic>;
    final data = json['data'] as List<dynamic>?;
    if (data == null) return const [];
    return [
      for (final m in data)
        if (m is Map<String, dynamic> && m['id'] is String) m['id'] as String,
    ];
  } catch (_) {
    return const [];
  } finally {
    if (client == null) c.close();
  }
}

/// "测试连接":发一次非流式最小请求验证配置。
Future<({bool ok, String message})> testOnlineConnection(
  OnlineConfig config, {
  http.Client? client,
}) async {
  final c = client ?? http.Client();
  try {
    final resp = await c.post(
      Uri.parse('${config.baseUrl}/chat/completions'),
      headers: {
        'Authorization': 'Bearer ${config.apiKey}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'model': config.model,
        'messages': [
          {'role': 'user', 'content': 'ping'}
        ],
        'max_tokens': 1,
      }),
    );
    return resp.statusCode == 200
        ? (ok: true, message: '连接正常')
        : (ok: false, message: apiErrorMessage(resp.statusCode));
  } catch (_) {
    return (ok: false, message: '网络错误,请检查连接');
  } finally {
    if (client == null) c.close();
  }
}
