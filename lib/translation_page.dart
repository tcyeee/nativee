import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'settings/app_settings.dart';
import 'settings/settings_controller.dart';
import 'settings/settings_page.dart';
import 'translation/translator.dart';
import 'translation/translator_factory.dart';

const _bg = Color(0xFF1e1e2e);
const _surface = Color(0xFF181825);
const _overlay = Color(0xFF313244);
const _text = Color(0xFFcdd6f4);
const _subtext = Color(0xFF6c7086);
const _resultText = Color(0xFFa6e3a1);
const _accent = Color(0xFF89b4fa);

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

class _TranslationPageState extends State<TranslationPage> {
  late Translator _translator;
  late AppSettings _builtFrom;
  final _inputController = TextEditingController();

  String _sourceLang = 'zh';
  String _targetLang = 'en';
  String _result = '';
  String? _error;
  bool _isTranslating = false;
  Timer? _debounce;
  StreamSubscription<String>? _sub;

  static const _languages = {'zh': '🇨🇳 中文', 'en': '🇺🇸 English'};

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
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => SettingsPage(controller: widget.settings)),
    );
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
      _result = '';
      _error = null;
      _isTranslating = false;
    });
  }

  ModelState get _modelState => _translator.state.value;

  String get _modelLabel {
    final s = widget.settings.value;
    if (s.backend == TranslationBackend.online) {
      return s.online.model.isEmpty ? '在线' : s.online.model;
    }
    return 'qwen2.5:7b';
  }

  void _onInputChanged(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      _sub?.cancel();
      _translator.cancel();
      setState(() {
        _result = '';
        _error = null;
        _isTranslating = false;
      });
      return;
    }
    if (_modelState != ModelState.ready) return;
    setState(() => _isTranslating = true);
    _debounce = Timer(const Duration(milliseconds: 800), () => _startTranslation(value));
  }

  void _startTranslation(String text) {
    _sub?.cancel();
    _translator.cancel();
    setState(() {
      _result = '';
      _error = null;
      _isTranslating = true;
    });
    _sub = _translator.translate(text, _sourceLang, _targetLang).listen(
      (chunk) {
        if (mounted) setState(() => _result += chunk);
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

  void _swapLanguages() {
    _sub?.cancel();
    _translator.cancel();
    setState(() {
      final tmp = _sourceLang;
      _sourceLang = _targetLang;
      _targetLang = tmp;
      final inputText = _inputController.text;
      _inputController.text = _result;
      _result = inputText;
    });
    if (_inputController.text.isNotEmpty && _modelState == ModelState.ready) {
      _debounce?.cancel();
      _startTranslation(_inputController.text);
    }
  }

  void _copyResult() {
    if (_result.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: _result));
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _sub?.cancel();
    _translator.state.removeListener(_onStateChanged);
    _inputController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _LanguageRow(
              sourceLang: _sourceLang,
              targetLang: _targetLang,
              languages: _languages,
              onSourceChanged: (v) {
                if (v != null && v != _targetLang) {
                  setState(() => _sourceLang = v);
                }
              },
              onTargetChanged: (v) {
                if (v != null && v != _sourceLang) {
                  setState(() => _targetLang = v);
                }
              },
              onSwap: _swapLanguages,
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _TextArea(
                label: '输入',
                controller: _inputController,
                onChanged: _onInputChanged,
                hint: '在这里输入需要翻译的文字...',
                readOnly: false,
              ),
            ),
            _Divider(isTranslating: _isTranslating, modelLabel: _modelLabel),
            Expanded(
              child: _ResultArea(
                result: _result,
                error: _error,
                onCopy: _copyResult,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _StatusBar(
                    backend: widget.settings.value.backend,
                    online: widget.settings.value.online,
                    modelState: _modelState,
                  ),
                ),
                IconButton(
                  key: const Key('openSettings'),
                  icon: const Icon(Icons.settings_outlined, color: _subtext, size: 18),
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

class _LanguageRow extends StatelessWidget {
  final String sourceLang;
  final String targetLang;
  final Map<String, String> languages;
  final ValueChanged<String?> onSourceChanged;
  final ValueChanged<String?> onTargetChanged;
  final VoidCallback onSwap;

  const _LanguageRow({
    required this.sourceLang,
    required this.targetLang,
    required this.languages,
    required this.onSourceChanged,
    required this.onTargetChanged,
    required this.onSwap,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: _LangDropdown(value: sourceLang, languages: languages, onChanged: onSourceChanged)),
        const SizedBox(width: 12),
        InkWell(
          onTap: onSwap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _overlay,
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Icon(Icons.swap_horiz, color: _accent, size: 20),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: _LangDropdown(value: targetLang, languages: languages, onChanged: onTargetChanged)),
      ],
    );
  }
}

class _LangDropdown extends StatelessWidget {
  final String value;
  final Map<String, String> languages;
  final ValueChanged<String?> onChanged;

  const _LangDropdown({
    required this.value,
    required this.languages,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _overlay),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          dropdownColor: _surface,
          style: const TextStyle(color: _text, fontSize: 14),
          icon: const Icon(Icons.arrow_drop_down, color: _subtext),
          onChanged: onChanged,
          items: languages.entries
              .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
              .toList(),
        ),
      ),
    );
  }
}

class _TextArea extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String hint;
  final bool readOnly;

  const _TextArea({
    required this.label,
    required this.controller,
    required this.onChanged,
    required this.hint,
    required this.readOnly,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _overlay),
      ),
      padding: const EdgeInsets.all(14),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(
                      color: _subtext, fontSize: 11, letterSpacing: 0.8)),
              const SizedBox(height: 8),
              Expanded(
                child: TextField(
                  controller: controller,
                  onChanged: onChanged,
                  maxLength: 2000,
                  maxLines: null,
                  expands: true,
                  readOnly: readOnly,
                  style: const TextStyle(
                      color: _text, fontSize: 15, height: 1.6),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: hint,
                    hintStyle: const TextStyle(
                        color: _subtext, fontStyle: FontStyle.italic),
                    counterText: '',
                  ),
                ),
              ),
            ],
          ),
          Positioned(
            bottom: 0,
            right: 0,
            child: Text(
              '${controller.text.length} / 2000',
              style: const TextStyle(color: _subtext, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  final bool isTranslating;
  final String modelLabel;
  const _Divider({required this.isTranslating, required this.modelLabel});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          const Expanded(child: Divider(color: _overlay)),
          const SizedBox(width: 8),
          isTranslating
              ? const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 1.5, color: _accent),
                )
              : Text(modelLabel, style: const TextStyle(color: _subtext, fontSize: 11)),
          const SizedBox(width: 8),
          const Expanded(child: Divider(color: _overlay)),
        ],
      ),
    );
  }
}

class _ResultArea extends StatelessWidget {
  final String result;
  final String? error;
  final VoidCallback onCopy;

  const _ResultArea({
    required this.result,
    required this.error,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final hasError = error != null;
    final isEmpty = result.isEmpty && !hasError;

    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: hasError ? Colors.redAccent.withValues(alpha: 0.5) : _overlay,
        ),
      ),
      padding: const EdgeInsets.all(14),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('翻译结果',
                  style: TextStyle(
                      color: _subtext, fontSize: 11, letterSpacing: 0.8)),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  child: Text(
                    hasError ? error! : (isEmpty ? '翻译结果将在这里显示...' : result),
                    style: TextStyle(
                      color: hasError
                          ? Colors.redAccent
                          : (isEmpty ? _subtext : _resultText),
                      fontSize: 15,
                      height: 1.6,
                      fontStyle: isEmpty ? FontStyle.italic : FontStyle.normal,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (result.isNotEmpty && !hasError)
            Positioned(
              bottom: 0,
              right: 0,
              child: GestureDetector(
                onTap: onCopy,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _overlay,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.copy, size: 12, color: _text),
                      SizedBox(width: 4),
                      Text('复制',
                          style: TextStyle(color: _text, fontSize: 11)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  final TranslationBackend backend;
  final OnlineConfig online;
  final ModelState modelState;
  const _StatusBar({required this.backend, required this.online, required this.modelState});

  @override
  Widget build(BuildContext context) {
    final (Color color, String label) = _status();
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 6),
        Expanded(child: Text(label, style: const TextStyle(color: _subtext, fontSize: 11))),
      ],
    );
  }

  (Color, String) _status() {
    if (backend == TranslationBackend.online) {
      return switch (modelState) {
        ModelState.ready => (const Color(0xFFa6e3a1), '在线 · ${online.model}'),
        ModelState.loading => (const Color(0xFFf9e2af), '连接中…'),
        ModelState.error => (Colors.redAccent, '请在设置中配置 API Key'),
      };
    }
    return switch (modelState) {
      ModelState.ready => (const Color(0xFFa6e3a1), '本地 · qwen2.5:7b · 就绪'),
      ModelState.loading => (const Color(0xFFf9e2af), '正在加载模型…'),
      ModelState.error => (Colors.redAccent, '本地引擎尚未接入'),
    };
  }
}
