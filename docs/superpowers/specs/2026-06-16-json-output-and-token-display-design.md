# JSON 输出与 Token 用量显示 — 设计

日期：2026-06-16

## 目标

1. **强制 AI 以 JSON 返回**翻译结果。中文输入返回 `{"翻译": "<英文>"}`；英文输入返回结构化雅思优化 `{"翻译", "改写", "建议"}`，其中 `翻译` 字段必有。
2. **显示本次请求消耗的 Token 数量**，展示在底部状态栏。

## 背景（现状）

- UI 仅依赖抽象 `Translator`；`ApiTranslator` 是唯一触碰 HTTP 的实现，通过 OpenAI 兼容 `/chat/completions` SSE 流式拿 `delta.content`。
- 客户端 `detectIsChinese` 做语言检测并分流 prompt：中文→英译（纯文本）、英文→雅思优化（纯文本分节 建议/改写/译文）。
- `translate` 返回 `Stream<String>`，UI 增量累加显示（打字机效果）；新输入取消在途生成。

## 关键决策（已与用户确认）

- **JSON 结构**：双向都用 JSON；英文输入多字段。
  - 中文输入：`{ "翻译": "Hello world" }`
  - 英文输入：`{ "翻译": "<中文译文>", "改写": "<优化后英文>", "建议": "<中文建议>" }`
- **流式**：保留 SSE 流式（开 `include_usage`），中途只转圈，**末尾解析** JSON 后一次性渲染。
- **Token 展示**：状态栏在「在线 · 模型名」后追加「· N tokens」。
- **接口形态**：`translate` 由 `Stream<String>` 改为 `Stream<TranslationResult>`，**末尾发射一次**结果再关闭（保留现有取消机制，不改成 `Future`）。
- **中文输入结果区**：直接显示译文正文，不加【翻译】标题；英文输入分节显示【翻译】【改写】【建议】。

## 详细设计

### 1. 接口与结果类型（`lib/translation/translator.dart`）

```dart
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

class TranslationResult {
  final String translation;   // 翻译(必有)
  final String? rewrite;      // 改写(仅英文输入)
  final String? suggestion;   // 建议(仅英文输入)
  final TokenUsage? usage;    // 部分供应商可能不返回 usage
  const TranslationResult({
    required this.translation,
    this.rewrite,
    this.suggestion,
    this.usage,
  });
}

abstract class Translator {
  // ...
  Stream<TranslationResult> translate(String text); // 末尾发射一次后关闭
}
```

取消语义不变：新输入触发 `_sub.cancel()` + `_translator.cancel()`，`_cleanup` 关闭旧 controller。

### 2. Prompt（`lib/translation/prompt.dart`）

更新两个共享指令常量为「只输出 JSON 对象，禁止 markdown 代码块与额外文字」：

- `_zhToEnInstruction`：翻译为英文，输出 `{"翻译": "<English translation>"}`。
- `_ieltsInstruction`：雅思考官视角，输出 `{"翻译": "<改写后英文的中文翻译>", "改写": "<优化后英文>", "建议": "<中文优化建议>"}`。

两个常量同时被 `buildTranslationPrompt` 与 `buildTranslationMessages` 引用，改常量即同步两者。**不发送 `response_format`** —— 自定义 Base URL 供应商未必支持，发送可能导致 400；改用强提示词 + 解析容错。

### 3. `ApiTranslator`（`lib/translation/api_translator.dart`）

- 请求体新增 `'stream_options': {'include_usage': true}`，保留 `'stream': true`。
- 解析逻辑由「只取 content delta」扩展为同时累积：
  - **content 文本**：累积所有 `choices[0].delta.content`。
  - **usage**：来自最后一个 `choices: []` 且带 `usage` 字段的 chunk。
- `_out` 改为 `StreamController<TranslationResult>`。流式行间不再向外发射；`onDone` 时：
  1. 去除可能的 ```json 围栏 / 首尾非 JSON 文本。
  2. `jsonDecode` → 提取 `翻译` / `改写` / `建议`。
  3. 组装 `TranslationResult`（含 usage）发射一次后关闭。
- **容错**：JSON 解析失败（或缺 `翻译` 字段）时降级——把累积原始文本整体作为 `translation`，`rewrite`/`suggestion` 为 null，仍带 usage，不报错。
- 错误路径（网络错误、非 200）保持不变，仍走 `TranslationException`。

### 4. UI（`lib/translation_page.dart`）

- **`_TranslationPageState`**：`String _result` 改为 `TranslationResult? _result`；`_startTranslation` 的 `listen.onData` 直接保存结果（不再累加）。
- **`_ResultArea`**：接收 `TranslationResult?`。
  - 空 / 翻译中：保持现有占位文案 + 转圈。
  - 中文输入结果（仅 `translation`，`rewrite`/`suggestion` 为 null）：直接显示译文正文。
  - 英文输入结果：分节渲染【翻译】【改写】【建议】。
- **`_StatusBar`**：新增可选 `int? tokens`；`ModelState.ready` 时若有 tokens 则拼成 `在线 · <model> · N tokens`，无则维持 `在线 · <model>`。
- 页面把 `_result?.usage?.totalTokens` 传入 `_StatusBar`。

### 5. 错误处理

- 网络/HTTP 错误：不变，`TranslationException` → 结果区红字。
- JSON 不合规：走第 3 节降级，原文当译文显示，不视为错误。

### 6. 测试（TDD）

- `test/translation/prompt_test.dart`：断言指令包含 JSON 字样与字段名（翻译/改写/建议）。
- `test/translation/api_translator_test.dart`：
  - MockClient 返回 JSON content 分片 + 末尾 usage chunk；断言解析出的字段值与 `TokenUsage`。
  - 英文输入用例：断言 翻译/改写/建议 三字段。
  - 非法 JSON 用例：断言降级为原文 `translation`。
- `test/support/fake_translator.dart`：`_current` 改为 `StreamController<TranslationResult>`；`emit`/`finish` 适配（emit 推一个 `TranslationResult`）。
- `test/translation_page_test.dart`：断言结构化展示（中文单段 / 英文分节）与状态栏 token 文案。

## 影响文件

- `lib/translation/translator.dart`（新增类型 + 接口签名）
- `lib/translation/prompt.dart`（指令常量）
- `lib/translation/api_translator.dart`（请求体、解析、发射）
- `lib/translation_page.dart`（状态字段、结果区、状态栏）
- `test/support/fake_translator.dart`
- `test/translation/prompt_test.dart`
- `test/translation/api_translator_test.dart`
- `test/translation_page_test.dart`

## 非目标（YAGNI）

- 不做服务端语言检测（保留客户端 `detectIsChinese`）。
- 不发送 `response_format`、不做按预设区分的 JSON mode。
- 不做 token 历史/累计统计，仅显示最近一次请求的总 token。
- 不做流式逐字渲染（已确认中途只转圈）。
