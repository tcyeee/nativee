import 'package:flutter/foundation.dart';

enum ModelState { loading, ready, error }

class TranslationException implements Exception {
  final String message;
  TranslationException(this.message);
  @override
  String toString() => message;
}

/// 一次请求的 token 用量(来自 OpenAI 兼容 usage 字段)。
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

/// 解析后的翻译结果。中文输入仅 [translation];英文输入另含 [rewrite]/[suggestion]。
class TranslationResult {
  final String translation; // 翻译
  final String? rewrite;    // 改写(仅英文输入)
  final String? suggestion; // 建议(仅英文输入)
  final TokenUsage? usage;  // 部分供应商可能不返回
  const TranslationResult({
    required this.translation,
    this.rewrite,
    this.suggestion,
    this.usage,
  });
}

/// UI 依赖的翻译抽象。实现可以是在线 API、也可以是测试 fake。
abstract class Translator {
  /// 模型/连接状态;UI 监听以显示 加载中/就绪/失败。
  ValueListenable<ModelState> get state;

  /// 启动时调用。配置不完整时把 state 置 error。
  Future<void> ensureLoaded();

  /// 翻译:自动检测输入语言(中文→英文;英文→雅思优化)。
  /// 末尾发射一次 [TranslationResult] 后关闭。
  /// 出错时流以 [TranslationException] 结束;取消不算错误(流正常结束、不发射)。
  Stream<TranslationResult> translate(String text);

  /// 取消在途生成。
  void cancel();

  void dispose();
}
