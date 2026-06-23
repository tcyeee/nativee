import 'package:flutter/foundation.dart';

enum ModelState { loading, ready, error }

/// 翻译意图,由输入区 Tab 键显式切换(取代旧的按语言自动判断):
/// - [translate] 纯翻译:中↔英,方向仍按输入语言自动判断;
/// - [ielts] 雅思优化:改写/建议/译文/更地道重写(为英文输入设计)。
enum TranslationMode { translate, ielts }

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

/// 改写区的一个片段:要么是未改动原文 [text],
/// 要么是一处改动([original]→[replacement] 带中文建议 [note])。
class RewriteSegment {
  final String? text;        // 未改动段
  final String? original;    // 改动:原词
  final String? replacement; // 改动:新词
  final String? note;        // 改动:中文建议
  const RewriteSegment.text(String this.text)
      : original = null,
        replacement = null,
        note = null;
  const RewriteSegment.edit({this.original, this.replacement, this.note})
      : text = null;

  bool get isEdit => text == null;
  String get display => text ?? replacement ?? '';
}

/// 解析后的翻译结果。中文输入仅 [translation];
/// 英文输入另含分段改写 [rewriteSegments]、更地道重写 [betterPhrasing]。
class TranslationResult {
  final String translation;                    // 翻译
  final List<RewriteSegment>? rewriteSegments; // 改写(分段,含痕迹;仅英文输入)
  final String? betterPhrasing;                // 更好的表述(仅英文输入)
  final TokenUsage? usage;                     // 部分供应商可能不返回
  const TranslationResult({
    required this.translation,
    this.rewriteSegments,
    this.betterPhrasing,
    this.usage,
  });
}

/// UI 依赖的翻译抽象。实现可以是在线 API、也可以是测试 fake。
abstract class Translator {
  /// 模型/连接状态;UI 监听以显示 加载中/就绪/失败。
  ValueListenable<ModelState> get state;

  /// 启动时调用。配置不完整时把 state 置 error。
  Future<void> ensureLoaded();

  /// 按 [mode] 翻译:translate 纯翻译(方向按语言自动判断),ielts 雅思优化。
  /// 末尾发射一次 [TranslationResult] 后关闭。
  /// 出错时流以 [TranslationException] 结束;取消不算错误(流正常结束、不发射)。
  Stream<TranslationResult> translate(String text, {required TranslationMode mode});

  /// 取消在途生成。
  void cancel();

  void dispose();
}
