# JSON 输出与 Token 用量显示 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让翻译 API 强制返回 JSON（中文→`{翻译}`；英文→`{翻译,改写,建议}`），UI 末尾解析并结构化展示，状态栏显示本次消耗的 token 数。

**Architecture:** `Translator.translate` 由 `Stream<String>` 改为末尾发射一次的 `Stream<TranslationResult>`。`ApiTranslator` 仍走 SSE 流式（开 `include_usage`），中途累积文本与 usage，`onDone` 时去围栏 → `jsonDecode` → 提取字段，解析失败降级为原文。UI 中途只转圈，拿到结果后结构化渲染并在状态栏拼接 token。

**Tech Stack:** Flutter (Dart), `package:http` + `MockClient`, `flutter_test`。

参考设计：`docs/superpowers/specs/2026-06-16-json-output-and-token-display-design.md`

---

## File Structure

- `lib/translation/translator.dart` — 新增 `TokenUsage`、`TranslationResult`；`translate` 改签名。
- `lib/translation/prompt.dart` — 两个指令常量改为「只输出 JSON」。
- `lib/translation/api_translator.dart` — 请求体加 `stream_options`；解析累积文本 + usage；新增顶层 `parseTranslationResult`。
- `lib/translation_page.dart` — `_result` 改为 `TranslationResult?`；`_ResultArea` 结构化渲染；`_StatusBar` 加 token。
- `test/translation/prompt_test.dart`、`test/translation/api_translator_test.dart`、`test/support/fake_translator.dart`、`test/translation_page_test.dart` — 配套更新。

---

## Task 1: Prompt 改为 JSON 指令

**Files:**
- Modify: `lib/translation/prompt.dart:9-21`
- Test: `test/translation/prompt_test.dart:13-45`

- [ ] **Step 1: 改测试断言为 JSON 字段**

把 `test/translation/prompt_test.dart` 中下面四个测试替换为：

```dart
  test('中文路径 prompt 要求 JSON 且含 翻译 字段与原文', () {
    final p = buildTranslationPrompt('你好');
    expect(p, contains('JSON'));
    expect(p, contains('翻译'));
    expect(p, contains('你好'));
  });

  test('英文路径 prompt 要求 JSON 含 翻译/改写/建议 与原文', () {
    final p = buildTranslationPrompt('I goed to school');
    expect(p, contains('JSON'));
    expect(p, contains('翻译'));
    expect(p, contains('改写'));
    expect(p, contains('建议'));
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
    expect(m.first.content, contains('建议'));
    expect(m.last.role, 'user');
    expect(m.last.content, 'Hello');
  });
```

`detectIsChinese` 组与 `ChatMessage.toJson` 测试保持不变。

- [ ] **Step 2: 运行测试,确认失败**

Run: `flutter test test/translation/prompt_test.dart`
Expected: FAIL（旧常量不含 `JSON`/`翻译`/`改写`/`建议`）。

- [ ] **Step 3: 改指令常量**

把 `lib/translation/prompt.dart` 的 `_zhToEnInstruction` 与 `_ieltsInstruction` 替换为：

```dart
const _zhToEnInstruction =
    'Translate the following Chinese text to English. '
    'Respond ONLY with a JSON object, no markdown code fences, no extra text:\n'
    '{"翻译": "<the English translation>"}';

const _ieltsInstruction =
    '你是一位资深雅思(IELTS)口语与写作考官。用户会给你一段英文。'
    '只输出一个 JSON 对象,不要 markdown 代码块,不要额外文字,结构如下:\n'
    '{"翻译": "<改写后英文的中文翻译>", '
    '"改写": "<优化后的英文>", '
    '"建议": "<针对语法、用词、地道度、雅思提分点的中文建议>"}';
```

- [ ] **Step 4: 运行测试,确认通过**

Run: `flutter test test/translation/prompt_test.dart`
Expected: PASS。

- [ ] **Step 5: Commit**

```bash
git add lib/translation/prompt.dart test/translation/prompt_test.dart
git commit -m "feat: prompt 改为强制 JSON 输出(翻译/改写/建议)"
```

---

## Task 2: 结果类型 + 接口 + ApiTranslator 解析 + 全量编译

本任务一次性把接口从 `Stream<String>` 切到 `Stream<TranslationResult>`，并同步所有实现与测试，使项目编译且测试通过。UI 暂只显示译文正文，结构化分节与 token 留到 Task 3。

**Files:**
- Modify: `lib/translation/translator.dart`
- Modify: `lib/translation/api_translator.dart`
- Modify: `test/translation/api_translator_test.dart`
- Modify: `test/support/fake_translator.dart`
- Modify: `lib/translation_page.dart`
- Modify: `test/translation_page_test.dart`

- [ ] **Step 1: 新增结果类型并改接口签名**

把 `lib/translation/translator.dart` 整文件替换为：

```dart
import 'package:flutter/foundation.dart';

enum ModelState { loading, ready, error }

class TranslationException implements Exception {
  final String message;
  TranslationException(this.message);
  @override
  String toString() => message;
}

/// 一次请求的 token 用量(来自 OpenAI 兼容 usage 字段)。
class TokenUsage {
  final int promptTokens;
  final int completionTokens;
  final int totalTokens;
  const TokenUsage({
    required this.promptTokens,
    required this.completionTokens,
    required this.totalTokens,
  });
}

/// 解析后的翻译结果。中文输入仅 [translation];英文输入另含 [rewrite]/[suggestion]。
class TranslationResult {
  final String translation; // 翻译
  final String? rewrite;    // 改写(仅英文输入)
  final String? suggestion; // 建议(仅英文输入)
  final TokenUsage? usage;  // 部分供应商可能不返回
  const TranslationResult({
    required this.translation,
    this.rewrite,
    this.suggestion,
    this.usage,
  });
}

/// UI 依赖的翻译抽象。实现可以是在线 API、也可以是测试 fake。
abstract class Translator {
  /// 模型/连接状态;UI 监听以显示 加载中/就绪/失败。
  ValueListenable<ModelState> get state;

  /// 启动时调用。配置不完整时把 state 置 error。
  Future<void> ensureLoaded();

  /// 翻译:自动检测输入语言(中文→英文;英文→雅思优化)。
  /// 末尾发射一次 [TranslationResult] 后关闭。
  /// 出错时流以 [TranslationException] 结束;取消不算错误(流正常结束、不发射)。
  Stream<TranslationResult> translate(String text);

  /// 取消在途生成。
  void cancel();

  void dispose();
}
```

- [ ] **Step 2: 改 ApiTranslator 的解析与请求**

把 `lib/translation/api_translator.dart` 第 16-117 行(从 `StreamSubscription` 字段到 `_cleanup` 方法)替换为下面内容；文件顶部 import、`_fail`、`apiErrorMessage`、`fetchOnlineModels`、`testOnlineConnection`、`cancel`/`dispose` 保持不变。

替换 `_sub`/`_out` 字段类型与 `translate`/`_send`/解析:

```dart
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
  Stream<TranslationResult> translate(String text) {
    if (text.trim().isEmpty) return const Stream<TranslationResult>.empty();
    if (!_config.isComplete) {
      return Stream<TranslationResult>.error(TranslationException('请在设置中配置在线 API'));
    }
    _cleanup();
    final out = StreamController<TranslationResult>();
    _out = out;
    _send(text, out);
    return out.stream;
  }

  Future<void> _send(String text, StreamController<TranslationResult> out) async {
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
    _sub = resp.stream.transform(utf8.decoder).transform(const LineSplitter()).listen(
      (line) {
        if (_out != out || out.isClosed) return;
        final ev = _parseLine(line);
        if (ev == null) return;
        if (ev.content != null) buf.write(ev.content);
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
```

- [ ] **Step 3: 新增 `_SseEvent`、`parseTranslationResult`、`_stripJsonFences`**

在 `lib/translation/api_translator.dart` 文件末尾(`ApiTranslator` 类之后、`apiErrorMessage` 之前或之后均可)追加:

```dart
/// 单行 SSE 解析的中间结果:content 增量与/或 usage。
class _SseEvent {
  final String? content;
  final TokenUsage? usage;
  _SseEvent(this.content, this.usage);
}

/// 把累积的原始响应解析成 [TranslationResult]。
/// 去除可能的 ```json 围栏后 jsonDecode 并取 翻译/改写/建议;
/// 解析失败或缺「翻译」时降级:把原文整体当译文。
TranslationResult parseTranslationResult(String raw, TokenUsage? usage) {
  final cleaned = _stripJsonFences(raw);
  try {
    final json = jsonDecode(cleaned) as Map<String, dynamic>;
    final t = json['翻译'];
    if (t is String && t.isNotEmpty) {
      final rewrite = json['改写'];
      final suggestion = json['建议'];
      return TranslationResult(
        translation: t,
        rewrite: rewrite is String && rewrite.isNotEmpty ? rewrite : null,
        suggestion: suggestion is String && suggestion.isNotEmpty ? suggestion : null,
        usage: usage,
      );
    }
  } catch (_) {
    // 落到降级
  }
  return TranslationResult(translation: raw.trim(), usage: usage);
}

/// 剥离 ```json ... ``` 或 ``` ... ``` 围栏。
String _stripJsonFences(String s) {
  var t = s.trim();
  if (t.startsWith('```')) {
    final firstNl = t.indexOf('\n');
    if (firstNl != -1) t = t.substring(firstNl + 1);
    if (t.endsWith('```')) t = t.substring(0, t.length - 3);
  }
  return t.trim();
}
```

注意:`translator.dart` 已 `import`，`api_translator.dart` 顶部已 `import 'translator.dart';`，`TokenUsage`/`TranslationResult` 可直接使用。

- [ ] **Step 4: 改 FakeTranslator 到新签名**

把 `test/support/fake_translator.dart` 的 `_current` 字段、`translate`、`emit` 替换为:

```dart
  StreamController<TranslationResult>? _current;
```

```dart
  @override
  Stream<TranslationResult> translate(String text) {
    translateCount++;
    lastText = text;
    _current = StreamController<TranslationResult>();
    return _current!.stream;
  }

  void emit(TranslationResult result) => _current?.add(result);
```

`finish`/`fail`/`cancel`/`dispose`/状态相关保持不变。

- [ ] **Step 5: 改 translation_page 到新类型(暂只显示译文)**

在 `lib/translation_page.dart` 做如下改动:

1. 状态字段(第 38 行附近)`String _result = '';` → `TranslationResult? _result;`
2. `_onInputChanged` 清空分支(第 96-100 行)`_result = '';` → `_result = null;`
3. `_onReturnFromSettings` 重置(第 85 行附近)`_result = '';` → `_result = null;`
4. `_startTranslation`(第 131-156 行)整体替换为:

```dart
  void _startTranslation(String text) {
    _sub?.cancel();
    _translator.cancel();
    setState(() {
      _result = null;
      _error = null;
      _isTranslating = true;
    });
    _sub = _translator.translate(text).listen(
      (result) {
        if (mounted) setState(() => _result = result);
      },
      onError: (Object e) {
        if (mounted) {
          setState(() {
            _error = e is TranslationException ? e.message : '翻译失败,请重试';
            _isTranslating = false;
          });
        }
      },
      onDone: () {
        if (mounted) setState(() => _isTranslating = false);
      },
      cancelOnError: true,
    );
  }
```

5. `build` 里 `_ResultArea`(第 178-184 行)改为传 `result: _result`:

```dart
              child: _ResultArea(
                result: _result,
                error: _error,
                isTranslating: _isTranslating,
              ),
```

6. 把 `_ResultArea` 类(第 352-406 行)替换为接收 `TranslationResult?`、暂只显示译文:

```dart
class _ResultArea extends StatelessWidget {
  final TranslationResult? result;
  final String? error;
  final bool isTranslating;

  const _ResultArea({
    required this.result,
    required this.error,
    required this.isTranslating,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final hasError = error != null;
    final isEmpty = result == null && !hasError;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('翻译结果',
                  style: TextStyle(color: c.subtext, fontSize: 11, letterSpacing: 0.8)),
              if (isTranslating) ...[
                const SizedBox(width: 8),
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 1.5, color: c.accent),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: SingleChildScrollView(
              child: Text(
                hasError ? error! : (isEmpty ? '翻译结果将在这里显示...' : result!.translation),
                style: TextStyle(
                  color: hasError ? c.red : (isEmpty ? c.subtext : c.green),
                  fontSize: 15,
                  height: 1.6,
                  fontStyle: isEmpty ? FontStyle.italic : FontStyle.normal,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 6: 改 translation_page_test 中依赖 emit 的用例**

把 `test/translation_page_test.dart` 中 `renders streamed chunks incrementally`(第 44-57 行)替换为:

```dart
  testWidgets('renders translation result', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '你好');
    await _submit(tester);
    t.emit(const TranslationResult(translation: 'Hello'));
    await tester.pump();
    expect(find.text('Hello'), findsOneWidget);
    t.finish();
    await tester.pump();
  });
```

其余用例(fail/translateCount/cancel/状态栏)不依赖 `emit`，保持不变。

- [ ] **Step 7: 改 api_translator_test 到新结果类型**

替换 `test/translation/api_translator_test.dart` 中下列用例:

把 `streams content deltas parsed from SSE`(第 18-26 行)替换为:

```dart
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

  test('parses 翻译/改写/建议 and usage tokens', () async {
    final client = MockClient.streaming((req, body) async => _sse([
          '{"choices":[{"delta":{"content":"{\\"翻译\\":\\"我去上学\\",\\"改写\\":\\"I went\\",\\"建议\\":\\"用过去式\\"}"}}]}',
          '{"choices":[],"usage":{"prompt_tokens":12,"completion_tokens":8,"total_tokens":20}}',
          '[DONE]',
        ]));
    final t = ApiTranslator(config: _cfg, client: client);
    final r = (await t.translate('I go to school').toList()).single;
    expect(r.translation, '我去上学');
    expect(r.rewrite, 'I went');
    expect(r.suggestion, '用过去式');
    expect(r.usage?.totalTokens, 20);
    expect(r.usage?.promptTokens, 12);
    expect(r.usage?.completionTokens, 8);
  });

  test('non-JSON output falls back to raw text as translation', () async {
    final client = MockClient.streaming((req, body) async => _sse([
          '{"choices":[{"delta":{"content":"just plain text"}}]}',
          '[DONE]',
        ]));
    final t = ApiTranslator(config: _cfg, client: client);
    final r = (await t.translate('你好').toList()).single;
    expect(r.translation, 'just plain text');
    expect(r.rewrite, isNull);
  });
```

把 `builds correct request`(第 28-43 行)中断言块补一行 `stream_options`:

```dart
    expect(json['model'], 'm1');
    expect(json['stream'], true);
    expect(json['stream_options'], {'include_usage': true});
    expect(json['messages'], isA<List<dynamic>>());
```

把 `cancel stops delivering further deltas`(第 70-82 行)替换为(取消后不再发射结果):

```dart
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
```

`blank text yields nothing`、`non-200`、`incomplete config`、`apiErrorMessage`、`fetchOnlineModels*`、`testOnlineConnection` 等保持不变。

- [ ] **Step 8: 运行全量测试与静态分析**

Run: `flutter test && flutter analyze`
Expected: 全部 PASS;analyze 无 error。

- [ ] **Step 9: Commit**

```bash
git add lib/translation/translator.dart lib/translation/api_translator.dart \
        lib/translation_page.dart test/support/fake_translator.dart \
        test/translation/api_translator_test.dart test/translation_page_test.dart
git commit -m "feat: translate 返回 TranslationResult,解析 JSON 与 token usage"
```

---

## Task 3: 结构化结果区 + 状态栏 token

**Files:**
- Modify: `lib/translation_page.dart`(`_ResultArea`、`_StatusBar`、`build`)
- Test: `test/translation_page_test.dart`

- [ ] **Step 1: 写失败的 widget 测试**

在 `test/translation_page_test.dart` 末尾(`main` 内最后一个 `testWidgets` 之后)追加:

```dart
  testWidgets('english result renders 翻译/改写/建议 sections', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), 'I go to school');
    await _submit(tester);
    t.emit(const TranslationResult(
      translation: '我去上学', rewrite: 'I went to school', suggestion: '用过去式',
    ));
    await tester.pump();
    expect(find.text('翻译'), findsOneWidget);
    expect(find.text('改写'), findsOneWidget);
    expect(find.text('建议'), findsOneWidget);
    expect(find.text('我去上学'), findsOneWidget);
    expect(find.text('I went to school'), findsOneWidget);
    expect(find.text('用过去式'), findsOneWidget);
  });

  testWidgets('status bar shows token count when usage present', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), '你好');
    await _submit(tester);
    t.emit(const TranslationResult(
      translation: 'Hello',
      usage: TokenUsage(promptTokens: 5, completionTokens: 7, totalTokens: 12),
    ));
    await tester.pump();
    expect(find.textContaining('12 tokens'), findsOneWidget);
  });
```

- [ ] **Step 2: 运行测试,确认失败**

Run: `flutter test test/translation_page_test.dart`
Expected: FAIL（无分节标题「改写」「建议」；状态栏无「12 tokens」）。

- [ ] **Step 3: `_ResultArea` 改为分节渲染**

把 `lib/translation_page.dart` 中 `_ResultArea` 的 `Expanded(child: SingleChildScrollView(...))` 部分替换为按结果分节;完整 `_ResultArea` 替换为:

```dart
class _ResultArea extends StatelessWidget {
  final TranslationResult? result;
  final String? error;
  final bool isTranslating;

  const _ResultArea({
    required this.result,
    required this.error,
    required this.isTranslating,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('翻译结果',
                  style: TextStyle(color: c.subtext, fontSize: 11, letterSpacing: 0.8)),
              if (isTranslating) ...[
                const SizedBox(width: 8),
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 1.5, color: c.accent),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Expanded(child: SingleChildScrollView(child: _body(c))),
        ],
      ),
    );
  }

  Widget _body(AppColors c) {
    if (error != null) {
      return Text(error!,
          style: TextStyle(color: c.red, fontSize: 15, height: 1.6));
    }
    final r = result;
    if (r == null) {
      return Text('翻译结果将在这里显示...',
          style: TextStyle(
              color: c.subtext, fontSize: 15, height: 1.6, fontStyle: FontStyle.italic));
    }
    // 中文输入:仅译文正文,不加标题。
    if (r.rewrite == null && r.suggestion == null) {
      return Text(r.translation,
          style: TextStyle(color: c.green, fontSize: 15, height: 1.6));
    }
    // 英文输入:分节展示。
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Section(label: '翻译', body: r.translation, color: c.green, c: c),
        if (r.rewrite != null)
          _Section(label: '改写', body: r.rewrite!, color: c.text, c: c),
        if (r.suggestion != null)
          _Section(label: '建议', body: r.suggestion!, color: c.subtext, c: c),
      ],
    );
  }
}

/// 结果区的一节:小标题 + 正文。
class _Section extends StatelessWidget {
  final String label;
  final String body;
  final Color color;
  final AppColors c;
  const _Section(
      {required this.label, required this.body, required this.color, required this.c});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(color: c.subtext, fontSize: 11, letterSpacing: 0.8)),
          const SizedBox(height: 4),
          Text(body, style: TextStyle(color: color, fontSize: 15, height: 1.6)),
        ],
      ),
    );
  }
}
```

- [ ] **Step 4: `_StatusBar` 加 token + `build` 传值**

把 `lib/translation_page.dart` 中 `_StatusBar` 替换为(新增 `tokens` 字段,ready 时拼接):

```dart
class _StatusBar extends StatelessWidget {
  final OnlineConfig online;
  final ModelState modelState;
  final int? tokens;
  const _StatusBar({required this.online, required this.modelState, this.tokens});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final (Color color, String label) = _status(c);
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 6),
        Expanded(child: Text(label, style: TextStyle(color: c.subtext, fontSize: 11))),
      ],
    );
  }

  (Color, String) _status(AppColors c) {
    return switch (modelState) {
      ModelState.ready => (
          c.green,
          tokens == null ? '在线 · ${online.model}' : '在线 · ${online.model} · $tokens tokens',
        ),
      ModelState.loading => (c.yellow, '连接中…'),
      ModelState.error => (c.red, '请在设置中配置 API Key'),
    };
  }
}
```

在 `build` 里给 `_StatusBar` 传 tokens(第 200-203 行附近):

```dart
                  child: _StatusBar(
                    online: widget.settings.value.online,
                    modelState: _modelState,
                    tokens: _result?.usage?.totalTokens,
                  ),
```

- [ ] **Step 5: 运行测试,确认通过**

Run: `flutter test test/translation_page_test.dart`
Expected: PASS（含两个新用例）。

- [ ] **Step 6: 全量测试 + 静态分析**

Run: `flutter test && flutter analyze`
Expected: 全部 PASS;analyze 无 error。

- [ ] **Step 7: Commit**

```bash
git add lib/translation_page.dart test/translation_page_test.dart
git commit -m "feat: 结果区分节展示(翻译/改写/建议)+ 状态栏显示 token 数"
```

---

## Task 4: 构建并安装验证

遵循全局规则:每次特性更新后构建并报告 .app 路径供用户验证。

- [ ] **Step 1: Release 构建**

Run: `flutter build macos --release`
Expected: 构建成功,产出 `build/macos/Build/Products/Release/nativee.app`。

- [ ] **Step 2: 安装到 /Applications**

Run: `./scripts/install.sh`
Expected: 覆盖安装成功。

- [ ] **Step 3: 报告**

向用户报告 .app 路径,并提示:中文输入应只显示英文译文;英文输入应显示【翻译】【改写】【建议】三节;状态栏出现「· N tokens」。

---

## Self-Review

- **Spec coverage:**
  - 「强制 JSON、英文含翻译」→ Task 1(prompt)+ Task 2(解析)。
  - 「JSON 结构 中文 {翻译} / 英文 {翻译,改写,建议}」→ Task 1 常量 + Task 2 `parseTranslationResult` + Task 3 渲染。
  - 「保留流式末尾解析」→ Task 2 `_send`/`onDone`。
  - 「token 显示在状态栏」→ Task 3 `_StatusBar`。
  - 「接口发射一次的 Stream」→ Task 2 `translate` 签名 + `onDone` 单发。
  - 「中文直接显示译文、英文分节」→ Task 3 `_body`。
  - 「JSON 不合规降级」→ Task 2 `parseTranslationResult` 降级分支 + 对应测试。
  - 「不发送 response_format」→ Task 2 请求体未含该字段。
  - 测试矩阵(prompt/api/fake/page)→ 各任务覆盖。
- **Placeholder scan:** 无 TBD/TODO;所有代码步骤含完整代码。
- **Type consistency:** `TranslationResult{translation,rewrite,suggestion,usage}`、`TokenUsage{promptTokens,completionTokens,totalTokens}`、`parseTranslationResult(String,TokenUsage?)`、`_SseEvent(content,usage)`、`Stream<TranslationResult> translate(...)` 在各任务间一致。
