import 'package:flutter/foundation.dart';

enum ModelState { loading, ready, error }

class TranslationException implements Exception {
  final String message;
  TranslationException(this.message);
  @override
  String toString() => message;
}

/// UI 依赖的翻译抽象。实现可以是本地 llama、也可以是测试 fake。
abstract class Translator {
  /// 模型加载状态;UI 监听以显示 加载中/就绪/失败。
  ValueListenable<ModelState> get state;

  /// 启动时调用,异步加载模型。失败时把 state 置 error。
  Future<void> ensureLoaded();

  /// 流式翻译:自动检测输入语言(中文→英文;英文→雅思优化)。
  /// 增量 yield 文本片段(UI 累加显示)。
  /// 出错时流以 [TranslationException] 结束;取消不算错误(流正常结束)。
  Stream<String> translate(String text);

  /// 取消在途生成。
  void cancel();

  void dispose();
}

/// 隔离第三方推理库的极小端口。唯一的实现 FllamaEngine 触碰 fllama。
abstract class LlamaEngine {
  /// 从绝对路径加载 GGUF;失败抛 [TranslationException]。
  Future<void> load(String modelPath);

  /// 对 prompt 流式生成,增量 yield token 文本。出错抛 [TranslationException]。
  Stream<String> generate(String prompt);

  /// 取消当前 generate。
  void cancel();

  void dispose();
}
