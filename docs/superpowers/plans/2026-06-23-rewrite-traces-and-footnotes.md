# 英文输入改写痕迹 + 建议脚注关联 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 英文输入时返回四区块(改写带痕迹 / 建议带脚注 / 翻译 / 更好的表述),改写处与建议条目用同号脚注一一对应。

**Architecture:** AI 把改写结果输出成一个有序「片段数组」(未改动段 `{t}` 或改动段 `{o,n,s}`)。客户端确定性遍历该数组:拼出带划除线+高亮+上标脚注号的改写区,并按改动顺序派生编号建议列表,脚注号天然对应。无需在文本里搜子串。

**Tech Stack:** Flutter / Dart;OpenAI 兼容 SSE 流(`ApiTranslator`);widget 测试用 `FakeTranslator`,解析测试用 `MockClient`。

## Global Constraints

- macOS 桌面应用,Flutter,纯离线测试(无真实网络)。
- 所有 UI 颜色取自 `AppColors.of(context)`(`c.green` / `c.text` / `c.subtext` / `c.red`)。
- 降级稳健:模型不合规或非法 JSON 时,绝不向用户暴露 `{...}` 或 ```` ``` ```` 围栏。
- TDD:每个任务先写失败测试再实现;频繁提交。
- 提交信息末行:`Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>`

## File Structure

- `lib/translation/prompt.dart` — 改 `_ieltsInstruction` 的 JSON schema(四字段 + 片段规则)。
- `lib/translation/translator.dart` — 新增 `RewriteSegment`;`TranslationResult` 用 `rewriteSegments`/`betterPhrasing` 取代 `rewrite`/`suggestion`。
- `lib/translation/api_translator.dart` — `parseTranslationResult` 解析新 schema,新增 `_parseSegments` 辅助。
- `lib/translation_page.dart` — 新增 `_RewriteSection`(痕迹)、`_SuggestionsSection`(脚注)、`_superscript` 辅助;改 `_body`。
- 测试:`test/translation/prompt_test.dart`、`test/translation/api_translator_test.dart`、`test/translation_page_test.dart`。

---

## Task 1: Prompt schema 改为四字段 + 片段规则

**Files:**
- Modify: `lib/translation/prompt.dart:14-19`(`_ieltsInstruction`)
- Test: `test/translation/prompt_test.dart`

**Interfaces:**
- Consumes: 无。
- Produces: `_ieltsInstruction` 文案要求 AI 输出 `{翻译, 改写[数组], 更好的表述}`;`buildTranslationPrompt`/`buildTranslationMessages` 签名不变。

- [ ] **Step 1: 更新失败测试**

把 `test/translation/prompt_test.dart` 中两处英文路径断言改为新 schema。替换原有
`'英文路径 prompt 要求 JSON 含 翻译/改写/建议 与原文'` 和
`'英文路径 messages: 雅思 JSON system 指令 + user 原文'` 两个 test 为:

```dart
  test('英文路径 prompt 要求 JSON 含 翻译/改写/更好的表述 与原文', () {
    final p = buildTranslationPrompt('I goed to school');
    expect(p, contains('JSON'));
    expect(p, contains('翻译'));
    expect(p, contains('改写'));
    expect(p, contains('更好的表述'));
    expect(p, contains('I goed to school'));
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
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/translation/prompt_test.dart`
Expected: FAIL —— 现有 `_ieltsInstruction` 不含 `更好的表述`。

- [ ] **Step 3: 改实现**

替换 `lib/translation/prompt.dart` 中的 `_ieltsInstruction` 常量为:

```dart
const _ieltsInstruction =
    '你是一位资深雅思(IELTS)口语与写作考官。用户会给你一段英文。'
    '只输出一个 JSON 对象,不要 markdown 代码块,不要额外文字,结构如下:\n'
    '{"翻译": "<改写后英文的中文翻译>", '
    '"改写": [<片段数组,见下>], '
    '"更好的表述": "<一个更地道、母语者风格的完整英文重写>"}\n'
    '「改写」是一个有序片段数组,把所有片段按序拼接即为改写后的完整英文:\n'
    '- 未改动的原文片段写成 {"t": "<原样英文,保留必要的空格和标点>"};\n'
    '- 每一处改动写成 {"o": "<改动前的原词或短语>", "n": "<改动后>", "s": "<中文说明:为什么这样改、雅思提分点>"};\n'
    '只在真正需要修改处切出改动片段,其余内容用 t 片段保留。若整句无需修改,改写数组只含一个 t 片段。';
```

- [ ] **Step 4: 跑测试确认通过**

Run: `flutter test test/translation/prompt_test.dart`
Expected: PASS(全部)。

- [ ] **Step 5: 提交**

```bash
git add lib/translation/prompt.dart test/translation/prompt_test.dart
git commit -m "feat(prompt): 英文输入改用四字段+片段数组 JSON schema

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

## Task 2: 数据模型迁移 + 解析新 schema

把 `TranslationResult` 的 `rewrite`/`suggestion` 字段替换为 `rewriteSegments`/`betterPhrasing`,这是跨文件改动,因此本任务同时更新模型、解析器、解析测试,并把 `translation_page.dart` 的渲染与既有 widget 测试改成能编译通过的最小实现(分段拼成纯文本 + 翻译 + 更好的表述,暂不做痕迹/建议;痕迹与建议在 Task 3、4 增强)。

**Files:**
- Modify: `lib/translation/translator.dart:24-36`(新增 `RewriteSegment`,改 `TranslationResult`)
- Modify: `lib/translation/api_translator.dart:157-180`(`parseTranslationResult` + 新增 `_parseSegments`/`_nonEmptyString`)
- Modify: `lib/translation_page.dart:404-419`(`_body` 英文分支最小渲染)
- Test: `test/translation/api_translator_test.dart`、`test/translation_page_test.dart`

**Interfaces:**
- Consumes: Task 1 的新 schema(`改写` 为数组,含 `更好的表述`)。
- Produces:
  - `class RewriteSegment` 带命名构造 `RewriteSegment.text(String text)` 与 `RewriteSegment.edit({String? original, String? replacement, String? note})`;getter `bool get isEdit`、`String get display`。
  - `TranslationResult({required String translation, List<RewriteSegment>? rewriteSegments, String? betterPhrasing, TokenUsage? usage})`。
  - `parseTranslationResult(String raw, TokenUsage? usage) -> TranslationResult`(签名不变)。

- [ ] **Step 1: 写失败的解析测试**

把 `test/translation/api_translator_test.dart` 中名为 `parses 翻译/改写/建议 and usage tokens` 的 test 替换为下面两个 test(其余 test 不动):

```dart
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
```

同文件中,把 `non-JSON output falls back...` test 里的 `expect(r.rewrite, isNull);` 改为 `expect(r.rewriteSegments, isNull);`。

- [ ] **Step 2: 跑测试确认失败(编译失败也算)**

Run: `flutter test test/translation/api_translator_test.dart`
Expected: FAIL —— `rewriteSegments`/`betterPhrasing` 尚不存在。

- [ ] **Step 3: 改模型 `translator.dart`**

把 `lib/translation/translator.dart` 第 24-36 行的 `TranslationResult` 定义替换为:

```dart
/// 改写区的一个片段:要么是未改动原文 [text],要么是一处改动([original]→[replacement] 带 [note])。
class RewriteSegment {
  final String? text;        // 未改动段
  final String? original;    // 改动:原词
  final String? replacement; // 改动:新词
  final String? note;        // 改动:中文建议
  const RewriteSegment.text(String this.text)
      : original = null,
        replacement = null,
        note = null;
  const RewriteSegment.edit({this.original, this.replacement, this.note})
      : text = null;

  bool get isEdit => text == null;
  String get display => text ?? replacement ?? '';
}

/// 解析后的翻译结果。中文输入仅 [translation];
/// 英文输入另含分段改写 [rewriteSegments]、更地道重写 [betterPhrasing]。
class TranslationResult {
  final String translation;                     // 翻译
  final List<RewriteSegment>? rewriteSegments;  // 改写(分段,含痕迹;仅英文输入)
  final String? betterPhrasing;                 // 更好的表述(仅英文输入)
  final TokenUsage? usage;                      // 部分供应商可能不返回
  const TranslationResult({
    required this.translation,
    this.rewriteSegments,
    this.betterPhrasing,
    this.usage,
  });
}
```

- [ ] **Step 4: 改解析器 `api_translator.dart`**

把 `lib/translation/api_translator.dart` 中 `parseTranslationResult`(约 157-180 行)整段替换为:

```dart
/// 把累积的原始响应解析成 [TranslationResult]。
/// 去围栏后 jsonDecode,取 翻译/改写(分段数组)/更好的表述;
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
  return TranslationResult(translation: cleaned, usage: usage);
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
```

- [ ] **Step 5: 改页面最小渲染 `translation_page.dart`**

把 `lib/translation_page.dart` `_body` 中第 404-419 行(从 `// 中文输入` 注释到英文分支 `Column` 结束)替换为下面的最小版本(痕迹/建议在后续任务增强):

```dart
    // 中文输入:仅译文正文,不加标题。
    if (r.rewriteSegments == null && r.betterPhrasing == null) {
      return Text(r.translation,
          style: TextStyle(color: c.green, fontSize: 15, height: 1.6));
    }
    // 英文输入:分块展示(改写痕迹/建议在后续任务增强)。
    final segs = r.rewriteSegments;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (segs != null)
          _Section(
            label: '改写',
            body: segs.map((s) => s.display).join(),
            color: c.text,
          ),
        _Section(label: '翻译', body: r.translation, color: c.green),
        if (r.betterPhrasing != null)
          _Section(label: '更好的表述', body: r.betterPhrasing!, color: c.text),
      ],
    );
```

- [ ] **Step 6: 改既有 widget 测试 `translation_page_test.dart`**

把 `english result renders 翻译/改写/建议 sections` test 替换为:

```dart
  testWidgets('english result renders 改写/翻译/更好的表述 sections', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), 'I go to school');
    await _submit(tester);
    t.emit(const TranslationResult(
      translation: '我去上学',
      rewriteSegments: [
        RewriteSegment.text('I '),
        RewriteSegment.edit(original: 'go', replacement: 'went', note: '用过去式'),
        RewriteSegment.text(' to school'),
      ],
      betterPhrasing: 'I walked to school.',
    ));
    await tester.pump();
    expect(find.text('改写'), findsOneWidget);
    expect(find.text('翻译'), findsOneWidget);
    expect(find.text('更好的表述'), findsOneWidget);
    expect(find.text('我去上学'), findsOneWidget);
    expect(find.text('I walked to school.'), findsOneWidget);
  });
```

`chinese result renders body without section headers` test 中保留 `expect(find.text('改写'), findsNothing);` 与 `expect(find.text('翻译'), findsNothing);`,删除 `expect(find.text('建议'), findsNothing);` 那一行(建议块在 Task 4 引入,本步尚未渲染,留着会误导;Task 4 会补回中文无建议的断言)。

- [ ] **Step 7: 跑全部测试确认通过**

Run: `flutter test`
Expected: PASS(全绿)。若有其他文件仍引用 `rewrite`/`suggestion`,按编译错误定位并改为新字段。

- [ ] **Step 8: 提交**

```bash
git add lib/translation/translator.dart lib/translation/api_translator.dart lib/translation_page.dart test/translation/api_translator_test.dart test/translation_page_test.dart
git commit -m "feat: TranslationResult 改用分段改写+更好的表述,解析新 schema

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

## Task 3: 改写区痕迹渲染(划除线 + 高亮 + 上标脚注号)

**Files:**
- Modify: `lib/translation_page.dart`(`_body` 改写块改用 `_RewriteSection`;文件末尾新增 `_RewriteSection`、`_superscript`、`_superscriptDigits`)
- Test: `test/translation_page_test.dart`

**Interfaces:**
- Consumes: `RewriteSegment`(`isEdit`/`text`/`original`/`replacement`)。
- Produces:
  - `class _RewriteSection extends StatelessWidget`,构造 `_RewriteSection({required List<RewriteSegment> segments})`;内部 `Text.rich` 带 `key: const Key('rewrite-rich')`。
  - 顶层 `String _superscript(int n)`(把数字转上标 Unicode,如 `1 -> '¹'`)。

- [ ] **Step 1: 写失败的 widget 测试**

在 `test/translation_page_test.dart` 新增:

```dart
  testWidgets('rewrite section shows strikethrough original, highlighted replacement, footnote', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), 'I go to school');
    await _submit(tester);
    t.emit(const TranslationResult(
      translation: '我去上学',
      rewriteSegments: [
        RewriteSegment.text('I '),
        RewriteSegment.edit(original: 'go', replacement: 'went', note: '用过去式'),
        RewriteSegment.text(' to school'),
      ],
    ));
    await tester.pump();

    final rich = tester.widget<RichText>(find.byKey(const Key('rewrite-rich')));
    final spans = <TextSpan>[];
    rich.text.visitChildren((s) {
      if (s is TextSpan) spans.add(s);
      return true;
    });
    // 原词 go 带划除线
    expect(
      spans.any((s) =>
          s.text == 'go' &&
          s.style?.decoration == TextDecoration.lineThrough),
      isTrue,
    );
    // 新词 went 加粗高亮
    expect(
      spans.any((s) =>
          s.text == 'went' && s.style?.fontWeight == FontWeight.w600),
      isTrue,
    );
    // 改写区整体含上标脚注号 ¹
    expect(rich.text.toPlainText(), contains('¹'));
  });
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/translation_page_test.dart --plain-name 'rewrite section shows strikethrough'`
Expected: FAIL —— 找不到 `Key('rewrite-rich')`(当前是纯文本 `_Section`)。

- [ ] **Step 3: 在 `_body` 改用 `_RewriteSection`**

把 Task 2 Step 5 里加的改写块:

```dart
        if (segs != null)
          _Section(
            label: '改写',
            body: segs.map((s) => s.display).join(),
            color: c.text,
          ),
```

替换为:

```dart
        if (segs != null) _RewriteSection(segments: segs),
```

- [ ] **Step 4: 在 `translation_page.dart` 末尾新增组件与辅助**

```dart
/// 改写区:遍历片段拼出「划除线原词 + 高亮新词 + 上标脚注号」的富文本。
class _RewriteSection extends StatelessWidget {
  final List<RewriteSegment> segments;
  const _RewriteSection({required this.segments});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final spans = <TextSpan>[];
    var n = 0;
    for (final s in segments) {
      if (!s.isEdit) {
        spans.add(TextSpan(text: s.text, style: TextStyle(color: c.text)));
        continue;
      }
      n++;
      final original = s.original;
      if (original != null && original.isNotEmpty) {
        spans.add(TextSpan(
          text: original,
          style: TextStyle(
              color: c.subtext, decoration: TextDecoration.lineThrough),
        ));
        spans.add(const TextSpan(text: ' '));
      }
      spans.add(TextSpan(
        text: s.replacement ?? '',
        style: TextStyle(color: c.green, fontWeight: FontWeight.w600),
      ));
      spans.add(TextSpan(
        text: _superscript(n),
        style: TextStyle(color: c.subtext),
      ));
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('改写',
              style:
                  TextStyle(color: c.subtext, fontSize: 11, letterSpacing: 0.8)),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: 15, height: 1.6),
              children: spans,
            ),
            key: const Key('rewrite-rich'),
          ),
        ],
      ),
    );
  }
}

const _superscriptDigits = ['⁰', '¹', '²', '³', '⁴', '⁵', '⁶', '⁷', '⁸', '⁹'];

/// 把整数转成上标 Unicode 字符(脚注号),如 12 -> '¹²'。
String _superscript(int n) =>
    n.toString().split('').map((d) => _superscriptDigits[int.parse(d)]).join();
```

- [ ] **Step 5: 跑测试确认通过**

Run: `flutter test test/translation_page_test.dart`
Expected: PASS(含新测试与既有测试)。

- [ ] **Step 6: 提交**

```bash
git add lib/translation_page.dart test/translation_page_test.dart
git commit -m "feat(ui): 改写区显示划除线原词+高亮新词+上标脚注号

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

## Task 4: 建议区(脚注编号列表,与改写同号对应)

**Files:**
- Modify: `lib/translation_page.dart`(`_body` 在改写块后插入 `_SuggestionsSection`;末尾新增 `_SuggestionsSection`、`_suggestionLine`)
- Test: `test/translation_page_test.dart`

**Interfaces:**
- Consumes: `RewriteSegment`(`isEdit`/`original`/`replacement`/`note`)、`_superscript`(Task 3 提供)。
- Produces: `class _SuggestionsSection extends StatelessWidget`,构造 `_SuggestionsSection({required List<RewriteSegment> edits})`(`edits` 已是仅改动段、按序)。

- [ ] **Step 1: 写失败的 widget 测试**

在 `test/translation_page_test.dart` 新增,并补回中文无建议断言:

```dart
  testWidgets('suggestions section lists numbered notes matching rewrite', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), 'I go to school every days');
    await _submit(tester);
    t.emit(const TranslationResult(
      translation: '我每天去上学',
      rewriteSegments: [
        RewriteSegment.text('I '),
        RewriteSegment.edit(original: 'go', replacement: 'went', note: '用过去式'),
        RewriteSegment.text(' to school every '),
        RewriteSegment.edit(original: 'days', replacement: 'day', note: 'every 后用单数'),
      ],
    ));
    await tester.pump();
    expect(find.text('建议'), findsOneWidget);
    expect(find.textContaining('go → went'), findsOneWidget);
    expect(find.textContaining('用过去式'), findsOneWidget);
    expect(find.textContaining('days → day'), findsOneWidget);
    expect(find.textContaining('every 后用单数'), findsOneWidget);
    // 第二条建议带上标 ²
    expect(find.textContaining('²'), findsOneWidget);
  });

  testWidgets('no suggestions section when rewrite has no edits', (tester) async {
    final t = FakeTranslator(initial: ModelState.ready);
    await _pump(tester, t);
    await tester.enterText(find.byType(TextField), 'It is fine.');
    await _submit(tester);
    t.emit(const TranslationResult(
      translation: '没问题。',
      rewriteSegments: [RewriteSegment.text('It is fine.')],
      betterPhrasing: 'It is fine.',
    ));
    await tester.pump();
    expect(find.text('建议'), findsNothing);
  });
```

并在 `chinese result renders body without section headers` test 末尾补回:

```dart
    expect(find.text('建议'), findsNothing);
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/translation_page_test.dart --plain-name 'suggestions section lists numbered notes'`
Expected: FAIL —— 当前未渲染「建议」块。

- [ ] **Step 3: 在 `_body` 插入建议块**

把 `_body` 英文分支的 `Column` children 改为(在改写后、翻译前插入建议):

```dart
    final segs = r.rewriteSegments;
    final edits = segs == null
        ? const <RewriteSegment>[]
        : segs.where((s) => s.isEdit).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (segs != null) _RewriteSection(segments: segs),
        if (edits.isNotEmpty) _SuggestionsSection(edits: edits),
        _Section(label: '翻译', body: r.translation, color: c.green),
        if (r.betterPhrasing != null)
          _Section(label: '更好的表述', body: r.betterPhrasing!, color: c.text),
      ],
    );
```

- [ ] **Step 4: 在 `translation_page.dart` 末尾新增 `_SuggestionsSection` 与 `_suggestionLine`**

```dart
/// 建议区:对每处改动按序编号,号码与改写区上标脚注号一致。
class _SuggestionsSection extends StatelessWidget {
  final List<RewriteSegment> edits;
  const _SuggestionsSection({required this.edits});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('建议',
              style:
                  TextStyle(color: c.subtext, fontSize: 11, letterSpacing: 0.8)),
          const SizedBox(height: 4),
          for (var i = 0; i < edits.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                _suggestionLine(i + 1, edits[i]),
                style: TextStyle(color: c.subtext, fontSize: 14, height: 1.5),
              ),
            ),
        ],
      ),
    );
  }
}

/// 一条建议文案:「² days → day  ——  every 后用单数」。
String _suggestionLine(int n, RewriteSegment e) {
  final from = e.original ?? '';
  final to = e.replacement ?? '';
  final note = e.note ?? '';
  return '${_superscript(n)}  $from → $to  ——  $note';
}
```

- [ ] **Step 5: 跑全部测试确认通过**

Run: `flutter test`
Expected: PASS(全绿)。

- [ ] **Step 6: 静态分析**

Run: `flutter analyze`
Expected: No issues found.

- [ ] **Step 7: 提交**

```bash
git add lib/translation_page.dart test/translation_page_test.dart
git commit -m "feat(ui): 建议区编号列表,脚注号与改写处一一对应

Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>"
```

---

## Task 5: 构建并安装验证(遵循项目约定)

**Files:** 无代码改动。

**Interfaces:** Consumes:前述全部任务。Produces:可运行的 `.app`。

- [ ] **Step 1: Release 构建**

Run: `flutter build macos --release`
Expected: 构建成功,产物在 `build/macos/Build/Products/Release/nativee.app`。

- [ ] **Step 2: 安装到 /Applications(用户启动的是安装副本)**

Run: `./scripts/install.sh`
Expected: 覆盖安装成功。报告 `.app` 路径供用户手动验证英文长句的四区块展示。

---

## Self-Review

**1. Spec coverage**
- 四区块(改写/建议/翻译/更好的表述) → Task 2(模型+最小渲染)、Task 3(改写痕迹)、Task 4(建议+顺序)。✓
- 改写痕迹(划除线+高亮) → Task 3。✓
- 建议脚注关联改写(同号) → Task 3 上标号 + Task 4 编号列表,均用 `_superscript(n)`,n 取改动段顺序。✓
- 新 JSON schema → Task 1(prompt)+ Task 2(解析)。✓
- 降级稳健 → Task 2 `parseTranslationResult` 保留 try/catch 降级 + `_parseSegments` 容错;测试覆盖「改写为字符串」「非法 JSON」。✓
- 更好的表述纯文本 → Task 2 用 `_Section`。✓
- YAGNI(不做点击跳转/流式分段) → 计划未引入。✓

**2. Placeholder scan:** 无 TBD/TODO;每个代码步骤含完整代码。✓

**3. Type consistency:** `RewriteSegment.text(String)` / `RewriteSegment.edit({original,replacement,note})` / `isEdit` / `display` 在 Task 2 定义,Task 3、4 一致使用;`_superscript(int)` 在 Task 3 定义,Task 4 复用;`rewriteSegments` / `betterPhrasing` 字段名跨任务一致;`_RewriteSection({segments})`、`_SuggestionsSection({edits})` 命名一致。✓
