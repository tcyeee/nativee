import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

class OllamaException implements Exception {
  final String message;
  OllamaException(this.message);
  @override
  String toString() => message;
}

class OllamaClient {
  final String baseUrl;
  final String model;
  final http.Client _httpClient;

  OllamaClient({
    this.baseUrl = 'http://localhost:11434',
    this.model = 'qwen2.5:7b',
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client();

  Future<bool> isConnected() async {
    try {
      final response = await _httpClient
          .get(Uri.parse('$baseUrl/api/tags'))
          .timeout(const Duration(seconds: 3));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<String> translate(String text, String from, String to) async {
    if (text.trim().isEmpty) return '';

    final http.Response response;
    try {
      response = await _httpClient
          .post(
            Uri.parse('$baseUrl/api/generate'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'model': model,
              'stream': false,
              'prompt': _buildPrompt(text, from, to),
            }),
          )
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw OllamaException('翻译超时，请重试');
    } catch (_) {
      throw OllamaException('ollama 未连接，请先运行 ollama serve');
    }

    if (response.statusCode == 404) {
      throw OllamaException('模型 $model 未找到，请运行 ollama pull $model');
    }
    if (response.statusCode != 200) {
      throw OllamaException('翻译失败 (${response.statusCode})');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return (data['response'] as String).trim();
  }

  String _buildPrompt(String text, String from, String to) {
    if (from == 'zh' && to == 'en') {
      return 'Translate the following Chinese text to English. '
          'Output only the translation, no explanations:\n\n$text';
    }
    return '将以下英文翻译成中文。只输出翻译结果，不要任何解释：\n\n$text';
  }
}
