import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'settings/app_settings.dart';
import 'settings/settings_controller.dart';
import 'settings/settings_page.dart';
import 'theme/app_theme.dart';
import 'translation/translator.dart';
import 'translation/translator_factory.dart';

class TranslationPage extends StatefulWidget {
  final SettingsController settings;
  final TranslatorFactory factory;

  /// 测试可直接注入一个 Translator,绕过工厂。
  final Translator? translatorOverride;

  const TranslationPage({
    super.key,
    required this.settings,
    TranslatorFactory? factory,
    this.translatorOverride,
  }) : factory = factory ?? defaultTranslatorFactory;

  @override
  State<TranslationPage> createState() => _TranslationPageState();
}

/// ⌘+↵ 提交后的短暂反馈:成功送出 / 被拒(空输入、模型未就绪)。
enum _SubmitFeedback { none, sent, emptyInput, notReady }

class _TranslationPageState extends State<TranslationPage> {
  late Translator _translator;
  late AppSettings _builtFrom;
  final _inputController = TextEditingController();
  final _inputFocus = FocusNode();

  TranslationResult? _result;
  String? _error;
  bool _isTranslating = false;
  StreamSubscription<TranslationResult>? _sub;

  _SubmitFeedback _feedback = _SubmitFeedback.none;
  Timer? _feedbackTimer;

  @override
  void initState() {
    super.initState();
    _builtFrom = widget.settings.value;
    _translator = widget.translatorOverride ?? widget.factory(_builtFrom);
    _translator.state.addListener(_onStateChanged);
    _translator.ensureLoaded();
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _openSettings() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black54,
      builder: (_) => SettingsPage(controller: widget.settings),
    );
    await widget.settings.persist();
    _onReturnFromSettings();
  }

  void _onReturnFromSettings() {
    final next = widget.settings.value;
    if (widget.translatorOverride != null || next == _builtFrom) {
      setState(() {}); // 仅刷新状态栏/分隔线文案
      return;
    }
    _sub?.cancel();
    _translator.cancel();
    _translator.state.removeListener(_onStateChanged);
    _translator.dispose();
    _builtFrom = next;
    _translator = widget.factory(next);
    _translator.state.addListener(_onStateChanged);
    _translator.ensureLoaded();
    setState(() {
      _result = null;
      _error = null;
      _isTranslating = false;
    });
  }

  ModelState get _modelState => _translator.state.value;

  void _onInputChanged(String value) {
    if (value.trim().isEmpty) {
      _sub?.cancel();
      _translator.cancel();
      setState(() {
        _result = null;
        _error = null;
        _isTranslating = false;
      });
      return;
    }
    setState(() {}); // 刷新字符计数
  }

  /// ⌘+Return 触发:翻译当前输入框内容。无论成功与否都给一次短暂反馈。
  void _onSubmit() {
    final text = _inputController.text;
    if (text.trim().isEmpty) {
      _flashFeedback(_SubmitFeedback.emptyInput);
      return;
    }
    if (_modelState != ModelState.ready) {
      _flashFeedback(_SubmitFeedback.notReady);
      return;
    }
    _flashFeedback(_SubmitFeedback.sent);
    _startTranslation(text);
  }

  /// 设置反馈状态并在 ~1.1s 后自动归零(边框淡回、提示恢复)。
  void _flashFeedback(_SubmitFeedback f) {
    _feedbackTimer?.cancel();
    setState(() => _feedback = f);
    _feedbackTimer = Timer(const Duration(milliseconds: 1100), () {
      if (mounted) setState(() => _feedback = _SubmitFeedback.none);
    });
  }

  void _startTranslation(String text) {
    _sub?.cancel();
    _translator.cancel();
    setState(() {
      _result = null;
      _error = null;
      _isTranslating = true;
    });
    _sub = _translator.translate(text).listen(
      (result) {
        if (mounted) setState(() => _result = result);
      },
      onError: (Object e) {
        if (mounted) {
          setState(() {
            _error = e is TranslationException ? e.message : '翻译失败,请重试';
            _isTranslating = false;
          });
        }
      },
      onDone: () {
        if (mounted) setState(() => _isTranslating = false);
      },
      cancelOnError: true,
    );
  }

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    _sub?.cancel();
    _translator.state.removeListener(_onStateChanged);
    _inputFocus.dispose();
    _inputController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _ResultArea(
                result: _result,
                error: _error,
                isTranslating: _isTranslating,
              ),
            ),
            const SizedBox(height: 12),
            _TextArea(
              label: '输入',
              controller: _inputController,
              focusNode: _inputFocus,
              onChanged: _onInputChanged,
              onSubmit: _onSubmit,
              hint: '在这里输入需要翻译的文字...',
              feedback: _feedback,
              maxHeight: MediaQuery.of(context).size.height * 0.3,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _StatusBar(
                    online: widget.settings.value.online,
                    modelState: _modelState,
                    tokens: _result?.usage?.totalTokens,
                  ),
                ),
                IconButton(
                  key: const Key('openSettings'),
                  icon: Icon(Icons.settings_outlined, color: c.subtext, size: 18),
                  onPressed: _openSettings,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TextArea extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmit;
  final String hint;
  final _SubmitFeedback feedback;

  /// 输入框默认 3 行,随内容增高,至多 [maxHeight](约 30vh)后内部滚动。
  final double maxHeight;

  const _TextArea({
    required this.label,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmit,
    required this.hint,
    required this.feedback,
    required this.maxHeight,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final borderColor = switch (feedback) {
      _SubmitFeedback.sent => c.accent,
      _SubmitFeedback.emptyInput || _SubmitFeedback.notReady => c.red,
      _SubmitFeedback.none => c.overlay,
    };
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.enter, meta: true): onSubmit,
              },
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                onChanged: onChanged,
                maxLength: 2000,
                minLines: 3,
                maxLines: null,
                style: TextStyle(color: c.text, fontSize: 15, height: 1.6),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: hint,
                  hintStyle: TextStyle(color: c.subtext, fontStyle: FontStyle.italic),
                  counterText: '',
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Spacer(),
              Text(label,
                  style: TextStyle(color: c.subtext, fontSize: 11, letterSpacing: 0.8)),
              const SizedBox(width: 10),
              Text(
                '${controller.text.length} / 2000',
                style: TextStyle(color: c.subtext, fontSize: 11),
              ),
              const SizedBox(width: 10),
              _FeedbackOrHint(feedback: feedback),
            ],
          ),
        ],
      ),
    );
  }
}

/// 输入区右下角:平时显示快捷键提示,⌘+↵ 后短暂显示提交反馈。
class _FeedbackOrHint extends StatelessWidget {
  final _SubmitFeedback feedback;
  const _FeedbackOrHint({required this.feedback});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final (Color color, String text)? msg = switch (feedback) {
      _SubmitFeedback.sent => (c.green, '已发送 ✓'),
      _SubmitFeedback.emptyInput => (c.red, '请输入文字'),
      _SubmitFeedback.notReady => (c.red, '模型未就绪'),
      _SubmitFeedback.none => null,
    };
    if (msg == null) return _ShortcutHint(color: c.subtext);
    return Text(
      msg.$2,
      style: TextStyle(color: msg.$1, fontSize: 11, fontWeight: FontWeight.w600),
    );
  }
}

/// 输入区右下角的「⌘ + ↵ 翻译」提示。
class _ShortcutHint extends StatelessWidget {
  final Color color;
  const _ShortcutHint({required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('⌘ + ↵',
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            )),
        const SizedBox(width: 4),
        Text('翻译', style: TextStyle(color: color, fontSize: 11)),
      ],
    );
  }
}

class _ResultArea extends StatelessWidget {
  final TranslationResult? result;
  final String? error;
  final bool isTranslating;

  const _ResultArea({
    required this.result,
    required this.error,
    required this.isTranslating,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('翻译结果',
                  style: TextStyle(color: c.subtext, fontSize: 11, letterSpacing: 0.8)),
              if (isTranslating) ...[
                const SizedBox(width: 8),
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 1.5, color: c.accent),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Expanded(child: SingleChildScrollView(child: _body(c))),
        ],
      ),
    );
  }

  Widget _body(AppColors c) {
    if (error != null) {
      return Text(error!,
          style: TextStyle(color: c.red, fontSize: 15, height: 1.6));
    }
    final r = result;
    if (r == null) {
      return Text('翻译结果将在这里显示...',
          style: TextStyle(
              color: c.subtext, fontSize: 15, height: 1.6, fontStyle: FontStyle.italic));
    }
    // 中文输入:仅译文正文,不加标题。
    if (r.rewriteSegments == null && r.betterPhrasing == null) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(r.translation,
                style: TextStyle(color: c.green, fontSize: 15, height: 1.6)),
          ),
          const SizedBox(width: 8),
          _CopyButton(text: r.translation),
        ],
      );
    }
    // 英文输入:改写(痕迹)→ 建议(脚注)→ 翻译 → 更好的表述。
    final segs = r.rewriteSegments;
    final edits = segs == null
        ? const <RewriteSegment>[]
        : segs.where((s) => s.isEdit).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (segs != null) _RewriteSection(segments: segs),
        if (edits.isNotEmpty) _SuggestionsSection(edits: edits),
        _Section(label: '翻译', body: r.translation, color: c.green),
        if (r.betterPhrasing != null)
          _Section(label: '更好的表述', body: r.betterPhrasing!, color: c.text),
      ],
    );
  }
}

/// 结果区的一节:小标题 + 正文。
class _Section extends StatelessWidget {
  final String label;
  final String body;
  final Color color;
  const _Section({required this.label, required this.body, required this.color});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(c, label, body),
          const SizedBox(height: 4),
          Text(body, style: TextStyle(color: color, fontSize: 15, height: 1.6)),
        ],
      ),
    );
  }
}

/// 结果区每一节的小标题行:标题 + 右侧复制按钮(复制 [copyText])。
Widget _sectionHeader(AppColors c, String label, String copyText) => Row(
      children: [
        Text(label,
            style: TextStyle(color: c.subtext, fontSize: 11, letterSpacing: 0.8)),
        const Spacer(),
        _CopyButton(text: copyText),
      ],
    );

/// 改写区:遍历片段拼出「划除线原词 + 高亮新词 + 上标脚注号」的富文本。
class _RewriteSection extends StatelessWidget {
  final List<RewriteSegment> segments;
  const _RewriteSection({required this.segments});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final spans = <TextSpan>[];
    var n = 0;
    for (final s in segments) {
      if (!s.isEdit) {
        spans.add(TextSpan(text: s.text, style: TextStyle(color: c.text)));
        continue;
      }
      n++;
      final original = s.original;
      if (original != null && original.isNotEmpty) {
        spans.add(TextSpan(
          text: original,
          style: TextStyle(
              color: c.subtext, decoration: TextDecoration.lineThrough),
        ));
        spans.add(const TextSpan(text: ' '));
      }
      spans.add(TextSpan(
        text: s.replacement ?? '',
        style: TextStyle(color: c.green, fontWeight: FontWeight.w600),
      ));
      spans.add(TextSpan(
        text: _superscript(n),
        style: TextStyle(color: c.subtext),
      ));
    }
    final rewritten = segments.map((s) => s.display).join();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(c, '改写', rewritten),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: 15, height: 1.6),
              children: spans,
            ),
            key: const Key('rewrite-rich'),
          ),
        ],
      ),
    );
  }
}

/// 建议区:对每处改动按序编号,号码与改写区上标脚注号一致。
class _SuggestionsSection extends StatelessWidget {
  final List<RewriteSegment> edits;
  const _SuggestionsSection({required this.edits});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final lines = [
      for (var i = 0; i < edits.length; i++) _suggestionLine(i + 1, edits[i]),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(c, '建议', lines.join('\n')),
          const SizedBox(height: 4),
          for (var i = 0; i < edits.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                _suggestionLine(i + 1, edits[i]),
                style: TextStyle(color: c.subtext, fontSize: 14, height: 1.5),
              ),
            ),
        ],
      ),
    );
  }
}

/// 一条建议文案:「² days → day  ——  every 后用单数」。
String _suggestionLine(int n, RewriteSegment e) {
  final from = e.original ?? '';
  final to = e.replacement ?? '';
  final note = e.note ?? '';
  return '${_superscript(n)}  $from → $to  ——  $note';
}

const _superscriptDigits = ['⁰', '¹', '²', '³', '⁴', '⁵', '⁶', '⁷', '⁸', '⁹'];

/// 把整数转成上标 Unicode 字符(脚注号),如 12 -> '¹²'。
String _superscript(int n) =>
    n.toString().split('').map((d) => _superscriptDigits[int.parse(d)]).join();

/// 复制按钮:点击把对应文本写入剪贴板,短暂显示 ✓ 反馈。
class _CopyButton extends StatefulWidget {
  final String text;
  const _CopyButton({required this.text});

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  bool _copied = false;
  Timer? _timer;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    _timer?.cancel();
    setState(() => _copied = true);
    _timer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Tooltip(
      message: _copied ? '已复制' : '复制',
      child: InkResponse(
        onTap: _copy,
        radius: 16,
        child: Icon(
          _copied ? Icons.check : Icons.copy_outlined,
          size: 15,
          color: _copied ? c.green : c.subtext,
        ),
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  final OnlineConfig online;
  final ModelState modelState;
  final int? tokens;
  const _StatusBar({required this.online, required this.modelState, this.tokens});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final (Color color, String label) = _status(c);
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 6),
        Expanded(child: Text(label, style: TextStyle(color: c.subtext, fontSize: 11))),
      ],
    );
  }

  (Color, String) _status(AppColors c) {
    return switch (modelState) {
      ModelState.ready => (
          c.green,
          '在线 · ${online.model}${tokens != null ? ' · $tokens tokens' : ''}',
        ),
      ModelState.loading => (c.yellow, '连接中…'),
      ModelState.error => (c.red, '请在设置中配置 API Key'),
    };
  }
}
