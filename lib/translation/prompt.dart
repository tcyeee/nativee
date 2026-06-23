import 'translator.dart';

/// 检测文本主要语言:汉字数 > 拉丁字母数 视为中文(多数字符为准)。
/// 汉字范围:CJK 统一表意文字基本区 U+4E00–U+9FFF([一-鿿])。
bool detectIsChinese(String text) {
  final cjk = RegExp(r'[一-鿿]').allMatches(text).length;
  final latin = RegExp(r'[A-Za-z]').allMatches(text).length;
  return cjk > latin;
}

const _zhToEnInstruction =
    'Translate the following Chinese text to English. '
    'Respond ONLY with a JSON object, no markdown code fences, no extra text:\n'
    '{"翻译": "<the English translation>"}';

const _enToZhInstruction =
    'Translate the following English text to Chinese. '
    'Respond ONLY with a JSON object, no markdown code fences, no extra text:\n'
    '{"翻译": "<the Chinese translation>"}';

const _ieltsInstruction =
    '你是一位资深雅思(IELTS)口语与写作考官。用户会给你一段文本(通常是英文)。'
    '只输出一个 JSON 对象,不要 markdown 代码块,不要额外文字。'
    '请严格按下面的字段顺序输出(更好的表述 在前、改写 居中、翻译 在后),'
    '这样前端可以在每个字段闭合时立即渲染,最有价值的「更好的表述」最先出现:\n'
    '{"更好的表述": "<一个更地道、母语者风格的完整英文重写>", '
    '"改写": [<片段数组,见下>], '
    '"翻译": "<改写后英文的中文翻译>"}\n'
    '「改写」是一个有序片段数组,把所有片段按序拼接即为改写后的完整英文:\n'
    '- 未改动的原文片段写成 {"t": "<原样英文,保留必要的空格和标点>"};\n'
    '- 每一处改动写成 {"o": "<改动前的原词或短语>", "n": "<改动后>", "s": "<中文说明:为什么这样改、雅思提分点>"};\n'
    '只在真正需要修改处切出改动片段,其余内容用 t 片段保留。若整句无需修改,改写数组只含一个 t 片段。';

/// 按 [mode] 选指令:translate 纯翻译(中文→英文 / 英文→中文,按语言定方向);
/// ielts 雅思优化(为英文输入设计,中文输入也照此指令处理)。
String _instructionFor(String text, TranslationMode mode) {
  if (mode == TranslationMode.ielts) return _ieltsInstruction;
  return detectIsChinese(text) ? _zhToEnInstruction : _enToZhInstruction;
}

/// 构造翻译提示词:指令(随 [mode] 与语言而定)+ 原文。
String buildTranslationPrompt(String text, TranslationMode mode) =>
    '${_instructionFor(text, mode)}\n\n$text';

/// 一条 chat 消息(OpenAI 兼容格式)。
class ChatMessage {
  final String role;
  final String content;
  const ChatMessage(this.role, this.content);

  Map<String, String> toJson() => {'role': role, 'content': content};
}

/// 把翻译意图构造成 chat 消息:system 给指令(随 [mode] 与语言而定),user 给原文。
/// 指令选择与 [buildTranslationPrompt] 同源([_instructionFor])。
List<ChatMessage> buildTranslationMessages(String text, TranslationMode mode) =>
    [ChatMessage('system', _instructionFor(text, mode)), ChatMessage('user', text)];
