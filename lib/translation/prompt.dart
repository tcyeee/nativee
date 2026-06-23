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

/// 构造翻译提示词:中文输入→译为英文;英文输入→雅思优化(建议/改写/译文)。
String buildTranslationPrompt(String text) {
  if (detectIsChinese(text)) {
    return '$_zhToEnInstruction\n\n$text';
  }
  return '$_ieltsInstruction\n\n$text';
}

/// 一条 chat 消息(OpenAI 兼容格式)。
class ChatMessage {
  final String role;
  final String content;
  const ChatMessage(this.role, this.content);

  Map<String, String> toJson() => {'role': role, 'content': content};
}

/// 把翻译意图构造成 chat 消息:system 给指令,user 给原文。
/// 指令从共享常量 [_zhToEnInstruction] / [_ieltsInstruction] 派发,与 [buildTranslationPrompt] 同源。
List<ChatMessage> buildTranslationMessages(String text) {
  final system = detectIsChinese(text) ? _zhToEnInstruction : _ieltsInstruction;
  return [ChatMessage('system', system), ChatMessage('user', text)];
}
