import 'package:flutter/material.dart';
import '../translation/api_translator.dart';
import 'app_settings.dart';
import 'settings_controller.dart';

const _bg = Color(0xFF1e1e2e);
const _surface = Color(0xFF181825);
const _overlay = Color(0xFF313244);
const _text = Color(0xFFcdd6f4);
const _subtext = Color(0xFF6c7086);
const _accent = Color(0xFF89b4fa);
const _green = Color(0xFFa6e3a1);
const _red = Color(0xFFf38ba8);

/// 可注入的连接测试函数(测试用 fake)。
typedef ConnectionTester = Future<({bool ok, String message})> Function(OnlineConfig config);

class SettingsPage extends StatefulWidget {
  final SettingsController controller;
  final ConnectionTester testConnection;

  // ignore: prefer_const_constructors_in_immutables
  SettingsPage({super.key, required this.controller, ConnectionTester? testConnection})
      : testConnection = testConnection ?? testOnlineConnection;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _baseUrl;
  late final TextEditingController _apiKey;
  late final TextEditingController _model;
  bool _obscure = true;
  bool _testing = false;
  ({bool ok, String message})? _testResult;

  SettingsController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    final o = _c.value.online;
    _baseUrl = TextEditingController(text: o.baseUrl);
    _apiKey = TextEditingController(text: o.apiKey);
    _model = TextEditingController(text: o.model);
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _apiKey.dispose();
    _model.dispose();
    super.dispose();
  }

  void _setBackend(TranslationBackend b) {
    _c.update(_c.value.copyWith(backend: b));
    setState(() {});
  }

  void _updateOnline() {
    _c.update(_c.value.copyWith(
      online: _c.value.online.copyWith(
        baseUrl: _baseUrl.text.trim(),
        apiKey: _apiKey.text,
        model: _model.text.trim(),
      ),
    ));
    setState(() => _testResult = null);
  }

  Future<void> _runTest() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final r = await widget.testConnection(_c.value.online);
    if (mounted) {
      setState(() {
        _testing = false;
        _testResult = r;
      });
    }
  }

  Future<void> _close() async {
    await _c.persist();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final backend = _c.value.backend;
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    key: const Key('settingsBack'),
                    icon: const Icon(Icons.arrow_back_ios_new, color: _accent, size: 18),
                    onPressed: _close,
                  ),
                  const Expanded(
                    child: Text('设置',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: _text, fontSize: 16, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 40),
                ],
              ),
              const SizedBox(height: 16),
              _segmented(backend),
              const SizedBox(height: 20),
              Expanded(
                child: SingleChildScrollView(
                  child: backend == TranslationBackend.local ? _localSection() : _onlineSection(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _segmented(TranslationBackend backend) {
    Widget seg(String label, TranslationBackend b, Key key) {
      final active = backend == b;
      return Expanded(
        child: GestureDetector(
          key: key,
          onTap: () => _setBackend(b),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: active ? _accent : Colors.transparent,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: active ? _bg : _subtext,
                    fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                    fontSize: 13)),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(7)),
      child: Row(children: [
        seg('本地模型', TranslationBackend.local, const Key('segLocal')),
        seg('在线 API', TranslationBackend.online, const Key('segOnline')),
      ]),
    );
  }

  Widget _localSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _overlay),
          ),
          child: const Row(children: [
            _Dot(_green),
            SizedBox(width: 8),
            Text('qwen2.5:7b', style: TextStyle(color: _text, fontWeight: FontWeight.w600)),
            Spacer(),
            Text('已就绪', style: TextStyle(color: _green, fontSize: 12)),
          ]),
        ),
        const SizedBox(height: 6),
        const Padding(
          padding: EdgeInsets.only(left: 4),
          child: Text('Q4_K_M · 约 4.7 GB · 已内嵌,完全离线运行',
              style: TextStyle(color: _subtext, fontSize: 11)),
        ),
        const SizedBox(height: 16),
        Opacity(
          opacity: 0.55,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _overlay),
            ),
            child: const Row(children: [
              Icon(Icons.download_outlined, color: _subtext, size: 18),
              SizedBox(width: 8),
              Text('下载其它模型', style: TextStyle(color: _subtext)),
              Spacer(),
              _Badge('即将支持'),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _onlineSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _field('Base URL', _baseUrl, const Key('baseUrlField'), hint: 'https://api.openai.com/v1'),
        const SizedBox(height: 12),
        _field('API Key', _apiKey, const Key('apiKeyField'),
            obscure: _obscure,
            suffix: IconButton(
              key: const Key('toggleObscure'),
              icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility,
                  color: _subtext, size: 18),
              onPressed: () => setState(() => _obscure = !_obscure),
            )),
        const SizedBox(height: 12),
        _field('模型名', _model, const Key('modelField'), hint: 'gpt-4o-mini'),
        const SizedBox(height: 16),
        Row(children: [
          ElevatedButton(
            key: const Key('testConnectionButton'),
            onPressed: _testing ? null : _runTest,
            style: ElevatedButton.styleFrom(
                backgroundColor: _overlay, foregroundColor: _text, elevation: 0),
            child: _testing
                ? const SizedBox(
                    width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: _accent))
                : const Text('测试连接'),
          ),
          const SizedBox(width: 12),
          if (_testResult != null)
            Expanded(
              child: Text(
                '${_testResult!.ok ? '✓ ' : '✗ '}${_testResult!.message}',
                style: TextStyle(color: _testResult!.ok ? _green : _red, fontSize: 12),
              ),
            ),
        ]),
        const SizedBox(height: 16),
        const Text('🔒 API Key 仅保存在本机钥匙串(Keychain),绝不上传',
            style: TextStyle(color: _subtext, fontSize: 11)),
      ],
    );
  }

  Widget _field(String label, TextEditingController controller, Key key,
      {String? hint, bool obscure = false, Widget? suffix}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: _subtext, fontSize: 11, letterSpacing: 0.6)),
        const SizedBox(height: 6),
        TextField(
          key: key,
          controller: controller,
          obscureText: obscure,
          onChanged: (_) => _updateOnline(),
          style: const TextStyle(color: _text, fontSize: 14),
          decoration: InputDecoration(
            isDense: true,
            hintText: hint,
            hintStyle: const TextStyle(color: _subtext),
            filled: true,
            fillColor: _surface,
            suffixIcon: suffix,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: const BorderSide(color: _overlay),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: const BorderSide(color: _accent),
            ),
          ),
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  final Color color;
  const _Dot(this.color);
  @override
  Widget build(BuildContext context) =>
      Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

class _Badge extends StatelessWidget {
  final String text;
  const _Badge(this.text);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: _overlay, borderRadius: BorderRadius.circular(10)),
        child: Text(text, style: const TextStyle(color: _subtext, fontSize: 10)),
      );
}
