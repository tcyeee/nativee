/// 检测文本主要语言:汉字数 > 拉丁字母数 视为中文(多数字符为准)。
/// 汉字范围:CJK 统一表意文字基本区 U+4E00–U+9FFF([一-鿿])。
bool detectIsChinese(String text) {
  final cjk = RegExp(r'[一-鿿]').allMatches(text).length;
  final latin = RegExp(r'[A-Za-z]').allMatches(text).length;
  return cjk > latin;
}

const _zhToEnInstruction =
    'Translate the following Chinese text to English. '
    'Output only the translation, no explanations.';

const _ieltsInstruction =
    '你是一位资深雅思(IELTS)口语与写作考官。用户会给你一段英文。'
    '请严格按以下格式用中文分节输出,不要添加额外内容:\n\n'
    '【优化建议】\n'
    '- 针对语法、用词、地道度、雅思提分点,用中文给出具体、可执行的建议。\n\n'
    '【改写】\n'
    '给出优化后的英文。\n\n'
    '【译文】\n'
    '给出改写后英文的中文翻译。';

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
