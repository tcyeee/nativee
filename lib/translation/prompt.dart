/// 构造翻译提示词。逻辑迁移自原 ollama_client.dart 的 _buildPrompt。
String buildTranslationPrompt(String text, String from, String to) {
  if (from == 'zh' && to == 'en') {
    return 'Translate the following Chinese text to English. '
        'Output only the translation, no explanations:\n\n$text';
  }
  return '将以下英文翻译成中文。只输出翻译结果,不要任何解释:\n\n$text';
}

/// 一条 chat 消息(OpenAI 兼容格式)。
class ChatMessage {
  final String role;
  final String content;
  const ChatMessage(this.role, this.content);

  Map<String, String> toJson() => {'role': role, 'content': content};
}

/// 把翻译意图构造成 chat 消息:system 给指令,user 给原文。
/// 文案与 [buildTranslationPrompt] 保持一致。
List<ChatMessage> buildTranslationMessages(String text, String from, String to) {
  if (from == 'zh' && to == 'en') {
    return [
      const ChatMessage('system',
          'Translate the following Chinese text to English. Output only the translation, no explanations.'),
      ChatMessage('user', text),
    ];
  }
  return [
    const ChatMessage('system', '将以下英文翻译成中文。只输出翻译结果,不要任何解释。'),
    ChatMessage('user', text),
  ];
}
