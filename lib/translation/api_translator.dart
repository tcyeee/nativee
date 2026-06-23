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
  StreamController<TranslationResult>? _out;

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
  Stream<TranslationResult> translate(String text, {required TranslationMode mode}) {
    if (text.trim().isEmpty) return const Stream<TranslationResult>.empty();
    if (!_config.isComplete) {
      return Stream<TranslationResult>.error(TranslationException('请在设置中配置在线 API'));
    }
    _cleanup();
    final out = StreamController<TranslationResult>();
    _out = out;
    _send(text, mode, out);
    return out.stream;
  }

  Future<void> _send(
      String text, TranslationMode mode, StreamController<TranslationResult> out) async {
    http.StreamedResponse resp;
    try {
      final req = http.Request('POST', Uri.parse('${_config.baseUrl}/chat/completions'))
        ..headers['Authorization'] = 'Bearer ${_config.apiKey}'
        ..headers['Content-Type'] = 'application/json'
        ..headers['Accept'] = 'text/event-stream'
        ..body = jsonEncode({
          'model': _config.model,
          'messages': [for (final m in buildTranslationMessages(text, mode)) m.toJson()],
          'stream': true,
          'stream_options': {'include_usage': true},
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

    final buf = StringBuffer();
    TokenUsage? usage;
    var emittedFields = 0; // 已渐进发射过的「闭合顶层字段」数,只在变多时再发
    _sub = resp.stream.transform(utf8.decoder).transform(const LineSplitter()).listen(
      (line) {
        if (_out != out || out.isClosed) return;
        final ev = _parseLine(line);
        if (ev == null) return;
        if (ev.content != null) {
          buf.write(ev.content);
          // 渐进渲染:某个顶层字段一旦闭合,立即把已闭合部分推给 UI。
          final fields = parseClosedTopLevelFields(buf.toString());
          if (fields.length > emittedFields) {
            emittedFields = fields.length;
            final partial = translationResultFromFields(fields, usage);
            if (partial != null) out.add(partial);
          }
        }
        if (ev.usage != null) usage = ev.usage;
      },
      onError: (Object _) {
        _sub = null;
        _fail(out, '网络错误,请检查连接');
      },
      onDone: () {
        _sub = null;
        if (_out == out && !out.isClosed) {
          out.add(parseTranslationResult(buf.toString(), usage));
          out.close();
        }
      },
      cancelOnError: true,
    );
  }

  void _fail(StreamController<TranslationResult> out, String message) {
    if (_out == out && !out.isClosed) {
      out.addError(TranslationException(message));
      out.close();
    }
  }

  /// 从一行 SSE 提取 content 增量与 usage(任一可能为 null)。
  static _SseEvent? _parseLine(String line) {
    if (!line.startsWith('data:')) return null;
    final data = line.substring(5).trim();
    if (data.isEmpty || data == '[DONE]') return null;
    try {
      final json = jsonDecode(data) as Map<String, dynamic>;
      String? content;
      final choices = json['choices'] as List<dynamic>?;
      if (choices != null && choices.isNotEmpty) {
        final delta = (choices.first as Map<String, dynamic>)['delta'] as Map<String, dynamic>?;
        content = delta?['content'] as String?;
      }
      final u = json['usage'];
      final usage = u is Map<String, dynamic> ? _usageFromJson(u) : null;
      return _SseEvent(content, usage);
    } catch (_) {
      return null; // 容忍心跳/注释/非 JSON 行
    }
  }

  static TokenUsage _usageFromJson(Map<String, dynamic> u) => TokenUsage(
        promptTokens: (u['prompt_tokens'] as num?)?.toInt() ?? 0,
        completionTokens: (u['completion_tokens'] as num?)?.toInt() ?? 0,
        totalTokens: (u['total_tokens'] as num?)?.toInt() ?? 0,
      );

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

/// 单行 SSE 解析的中间结果:content 增量与/或 usage。
class _SseEvent {
  final String? content;
  final TokenUsage? usage;
  _SseEvent(this.content, this.usage);
}

/// 把累积的原始响应解析成 [TranslationResult]。
/// 去除可能的 ```json 围栏后 jsonDecode,取 翻译/改写(分段数组)/更好的表述;
/// 解析失败或缺「翻译」时降级:把去围栏文本整体当译文。
TranslationResult parseTranslationResult(String raw, TokenUsage? usage) {
  final cleaned = _stripJsonFences(raw);
  try {
    final json = jsonDecode(cleaned) as Map<String, dynamic>;
    final t = json['翻译'];
    if (t is String && t.isNotEmpty) {
      return TranslationResult(
        translation: t,
        rewriteSegments: _parseSegments(json['改写']),
        betterPhrasing: _nonEmptyString(json['更好的表述']),
        usage: usage,
      );
    }
  } catch (_) {
    // 落到降级
  }
  // 降级:用去围栏后的文本,避免把 ```json 标记暴露给用户。
  return TranslationResult(translation: cleaned, usage: usage);
}

/// 用「已闭合字段」构造一次中间结果(渐进渲染用)。
/// 没有任何可展示字段时返回 null;翻译尚未闭合时用空串占位
/// (UI 据 [TranslationResult] 的 rewriteSegments/betterPhrasing 区分中英版式)。
TranslationResult? translationResultFromFields(
  Map<String, dynamic> fields,
  TokenUsage? usage,
) {
  final t = fields['翻译'];
  final translation = t is String ? t : null;
  final segs = _parseSegments(fields['改写']);
  final better = _nonEmptyString(fields['更好的表述']);
  if ((translation == null || translation.isEmpty) && segs == null && better == null) {
    return null;
  }
  return TranslationResult(
    translation: translation ?? '',
    rewriteSegments: segs,
    betterPhrasing: better,
    usage: usage,
  );
}

/// 从一段「可能尚未写完」的 JSON 对象文本中,提取所有**已闭合**的顶层键值对。
/// 流式场景下,某字段的值一旦闭合即可解析展示;遇到第一个未闭合处即停止。
/// 非对象 / 无任何闭合字段时返回空 map。
Map<String, dynamic> parseClosedTopLevelFields(String raw) {
  final s = _stripJsonFences(raw);
  final out = <String, dynamic>{};
  final n = s.length;
  var i = _skipWs(s, 0);
  if (i >= n || s[i] != '{') return out;
  i++; // 吃掉 '{'
  while (true) {
    i = _skipWs(s, i);
    if (i >= n || s[i] == '}') break;
    if (s[i] != '"') break; // 期望键的起始引号
    final key = _scanString(s, i);
    if (key == null) break; // 键未闭合
    i = _skipWs(s, key.end);
    if (i >= n || s[i] != ':') break;
    i = _skipWs(s, i + 1);
    if (i >= n) break;
    final end = _scanValueEnd(s, i);
    if (end == null) break; // 值未闭合,后续皆不完整
    try {
      out[key.value] = jsonDecode(s.substring(i, end));
    } catch (_) {
      break;
    }
    i = _skipWs(s, end);
    if (i < n && s[i] == ',') {
      i++;
      continue;
    }
    break; // '}' 或还没来更多内容
  }
  return out;
}

int _skipWs(String s, int i) {
  while (i < s.length) {
    final c = s.codeUnitAt(i);
    if (c != 0x20 && c != 0x09 && c != 0x0a && c != 0x0d) break;
    i++;
  }
  return i;
}

/// 从 [start]('"') 起扫一个 JSON 字符串;闭合则返回其解码值与结束位置,否则 null。
({String value, int end})? _scanString(String s, int start) {
  final n = s.length;
  var i = start + 1;
  while (i < n) {
    final ch = s[i];
    if (ch == r'\') {
      i += 2;
      continue;
    }
    if (ch == '"') {
      try {
        return (value: jsonDecode(s.substring(start, i + 1)) as String, end: i + 1);
      } catch (_) {
        return null;
      }
    }
    i++;
  }
  return null;
}

/// 从 [start] 起扫一个 JSON 值;闭合则返回结束位置(后一位),否则 null。
/// 顶层值仅会是 string / array / object,数字/字面量从简处理。
int? _scanValueEnd(String s, int start) {
  final n = s.length;
  final ch = s[start];
  if (ch == '"') return _scanString(s, start)?.end;
  if (ch == '{' || ch == '[') {
    var depth = 0;
    var inStr = false;
    var i = start;
    while (i < n) {
      final c = s[i];
      if (inStr) {
        if (c == r'\') {
          i += 2;
          continue;
        }
        if (c == '"') inStr = false;
        i++;
        continue;
      }
      if (c == '"') {
        inStr = true;
      } else if (c == '{' || c == '[') {
        depth++;
      } else if (c == '}' || c == ']') {
        depth--;
        if (depth == 0) return i + 1;
      }
      i++;
    }
    return null;
  }
  // 数字 / true / false / null:扫到分隔符;未遇到则可能未写完。
  var i = start;
  while (i < n && s[i] != ',' && s[i] != '}' && s[i] != ']') {
    i++;
  }
  return i >= n ? null : i;
}

/// 把「改写」字段解析为片段列表;非数组/空 → null。
List<RewriteSegment>? _parseSegments(Object? raw) {
  if (raw is! List) return null;
  final segs = <RewriteSegment>[];
  for (final e in raw) {
    if (e is! Map) continue;
    final t = e['t'];
    if (t is String) {
      segs.add(RewriteSegment.text(t));
      continue;
    }
    final o = e['o'], n = e['n'], s = e['s'];
    segs.add(RewriteSegment.edit(
      original: o is String ? o : null,
      replacement: n is String ? n : null,
      note: s is String ? s : null,
    ));
  }
  return segs.isEmpty ? null : segs;
}

String? _nonEmptyString(Object? v) => v is String && v.isNotEmpty ? v : null;

/// 剥离 ```json ... ``` 或 ``` ... ``` 围栏。
String _stripJsonFences(String s) {
  var t = s.trim();
  if (t.startsWith('```')) {
    final firstNl = t.indexOf('\n');
    if (firstNl != -1) t = t.substring(firstNl + 1);
    final lastFence = t.lastIndexOf('```');
    if (lastFence != -1) t = t.substring(0, lastFence);
  }
  return t.trim();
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
