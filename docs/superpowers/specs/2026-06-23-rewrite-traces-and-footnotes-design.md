# 英文输入:改写痕迹 + 建议脚注关联 设计

## 背景

英文输入当前走「雅思优化」路径,AI 返回 JSON `{翻译, 改写, 建议}`,UI 用 `_Section`
按 翻译/改写/建议 三块纯文本展示(见 [api_translator.dart](../../../lib/translation/api_translator.dart)
`parseTranslationResult`、[translation_page.dart](../../../lib/translation_page.dart) `_body`)。

需求:英文长句返回 **四个区块** —— 改写、建议、翻译、更好的表述,其中:

1. **改写** 要能看到修改痕迹(删除划除线 + 新增高亮)。
2. **建议** 每一条用脚注关联到「改写」里对应的那处改动(同号对应)。

## 核心机制:AI 输出"分段数组"

让 AI 把改写结果输出成一个**有序片段数组**,每段要么是未改动原文,要么是一处改动。
渲染完全确定性,不需要在文本里搜子串定位,脚注号天然按改动顺序对应。

### 新 JSON Schema(`_ieltsInstruction`)

```json
{
  "翻译": "<针对改写后英文的中文译文>",
  "改写": [
    {"t": "I "},
    {"o": "think", "n": "believe", "s": "更正式、更有信心"},
    {"t": " it "},
    {"o": "is good", "n": "is a solid approach", "s": "避免笼统的 good,更具体"}
  ],
  "更好的表述": "<一个更地道的母语者风格完整英文版本>"
}
```

片段规则(写进 prompt 指令):
- 未改动段:`{"t": "<原样英文,含必要空格/标点>"}`。
- 改动段:`{"o": "<改写前原词/短语>", "n": "<改写后>", "s": "<中文建议:为何这样改>"}`。
- 数组顺序即英文阅读顺序;把 `t` 与改动段的 `n` 依次拼接即得完整改写后英文。
- 没有改动的句子,`改写` 可只含一个 `{"t": ...}` 段;`建议` 即为空。

## 组件改动

### 1. `lib/translation/prompt.dart`
- 改写 `_ieltsInstruction`:要求只输出上述四字段 JSON,无 markdown 围栏;说明分段规则。
- `detectIsChinese` 与中文路径 `_zhToEnInstruction` 不变。

### 2. `lib/translation/translator.dart`(数据模型)
- 新增 `RewriteSegment`:
  ```dart
  class RewriteSegment {
    final String? text;        // 未改动段原文
    final String? original;    // 改动:原词
    final String? replacement; // 改动:新词
    final String? note;        // 改动:中文建议
    const RewriteSegment.text(this.text)
        : original = null, replacement = null, note = null;
    const RewriteSegment.edit({this.original, this.replacement, this.note})
        : text = null;
    bool get isEdit => text == null;
  }
  ```
- `TranslationResult` 调整:保留 `translation` / `usage`;
  把原 `String? rewrite` / `String? suggestion` 替换为
  `List<RewriteSegment>? rewriteSegments` 与 `String? betterPhrasing`。
  建议列表在 UI 端从 `rewriteSegments` 里按序派生(改动段的 `note`),不单独存字段。
- 注释更新:说明英文输入含分段改写与更好的表述。

### 3. `lib/translation/api_translator.dart`(解析)
- `parseTranslationResult`:去围栏后 `jsonDecode`,读 `翻译`(必需,String 非空)。
  - 读 `改写`:若为 List,逐元素解析为 `RewriteSegment`(有 `t` → text 段;有 `o`/`n`/`s`
    → edit 段);非 List 或缺失 → `rewriteSegments = null`。
  - 读 `更好的表述`:String 非空 → `betterPhrasing`,否则 null。
  - 缺「翻译」或 `jsonDecode` 失败 → 维持现有降级:`_stripJsonFences` 后整体当译文,
    `rewriteSegments`/`betterPhrasing` 均 null。
- `_stripJsonFences` 不变。

### 4. `lib/translation_page.dart`(渲染)
- `_body`:
  - 中文输入(`rewriteSegments == null && betterPhrasing == null`):维持纯译文展示。
  - 英文输入:按顺序四块 —— **改写 → 建议 → 翻译 → 更好的表述**。
- 新增 `_RewriteSection`:用 `Text.rich` 拼 `TextSpan`:
  - text 段:常规色。
  - edit 段:`original` 划除线(`decoration: lineThrough`,淡色 `c.subtext`)+ 空格 +
    `replacement` 高亮(`c.green`,加粗)+ 上标脚注号(小字、`c.subtext`,如 `¹`)。
  - 脚注号 = 该改动在数组中的出现序号(1-based)。
- 新增 `_SuggestionsSection`:遍历改动段,编号列表,每行
  `¹  think → believe  —— 更正式、更有信心`(号码与改写区一致)。无改动则不渲染该块。
- 翻译、更好的表述 复用现有 `_Section`(纯文本)。

### 5. 测试
- `test/translation/prompt_test.dart`:英文输入 prompt 含新四字段 schema 关键字;中文路径不变。
- `test/translation/api_translator_test.dart`(或解析测试文件):
  - 分段 JSON → 正确的 `rewriteSegments`(text/edit 段)+ `betterPhrasing`。
  - `改写` 为普通字符串 / 缺失 → `rewriteSegments == null`,不抛异常。
  - 缺「翻译」/ 非法 JSON → 降级纯文本。
- 既有的 widget 测试(`FakeTranslator`)新增:构造带分段的 `TranslationResult`,
  断言渲染出划除线 + 高亮 + 脚注号,且建议条数/编号与改动段一致。

## 设计决策

- **「更好的表述」纯文本**,不带痕迹(它是从头重写的地道版,而非对原文打补丁)。
- **脚注静态编号对应**(改写处¹ ↔ 建议第1条),v1 不做点击跳转/高亮联动。
- **建议从分段派生**,不在数据模型里冗余存储,保证两块永远一致。
- **降级稳健**:模型不产出数组就退回纯文本改写或纯译文,绝不向用户暴露 `{...}`/围栏。

## YAGNI(本期不做)

- 脚注点击跳转、悬停高亮联动。
- 「更好的表述」的痕迹对比。
- 流式中途渲染分段(仍在流结束时一次性解析,与现状一致)。
