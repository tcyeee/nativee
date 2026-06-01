/// 构造翻译提示词。逻辑迁移自原 ollama_client.dart 的 _buildPrompt。
String buildTranslationPrompt(String text, String from, String to) {
  if (from == 'zh' && to == 'en') {
    return 'Translate the following Chinese text to English. '
        'Output only the translation, no explanations:\n\n$text';
  }
  return '将以下英文翻译成中文。只输出翻译结果,不要任何解释:\n\n$text';
}
