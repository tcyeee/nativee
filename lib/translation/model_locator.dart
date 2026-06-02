import 'package:flutter/services.dart';
import 'translator.dart';

const _channel = MethodChannel('nativee/model');

/// 返回内嵌 GGUF 在 app bundle 内的绝对路径。
Future<String> resolveModelPath() async {
  final path = await _channel.invokeMethod<String>('modelPath');
  if (path == null || path.isEmpty) {
    throw TranslationException('模型加载失败');
  }
  return path;
}
