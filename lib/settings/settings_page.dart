import 'dart:async';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../translation/api_translator.dart';
import 'app_settings.dart';
import 'settings_controller.dart';

/// 可注入的连接测试函数(测试用 fake)。
typedef ConnectionTester = Future<({bool ok, String message})> Function(OnlineConfig config);

/// 可注入的模型列表拉取函数(测试用 fake)。
typedef ModelsFetcher = Future<List<String>> Function(OnlineConfig config);

class SettingsPage extends StatefulWidget {
  final SettingsController controller;
  final ConnectionTester testConnection;
  final ModelsFetcher fetchModels;

  // ignore: prefer_const_constructors_in_immutables
  SettingsPage({
    super.key,
    required this.controller,
    ConnectionTester? testConnection,
    ModelsFetcher? fetchModels,
  })  : testConnection = testConnection ?? testOnlineConnection,
        fetchModels = fetchModels ?? fetchOnlineModels;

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

  List<String> _models = const [];
  bool _fetching = false;
  String? _fetchHint;
  Timer? _fetchDebounce;

  SettingsController get _c => widget.controller;
  ApiProvider get _provider => _c.value.provider;

  @override
  void initState() {
    super.initState();
    final cfg = _c.value.currentProvider;
    _baseUrl = TextEditingController(text: cfg.baseUrl);
    _apiKey = TextEditingController(text: cfg.apiKey);
    _model = TextEditingController(text: cfg.model);
    _models = kProviderPresets[_provider]!.models;
    _scheduleFetch();
  }

  @override
  void dispose() {
    _fetchDebounce?.cancel();
    _baseUrl.dispose();
    _apiKey.dispose();
    _model.dispose();
    super.dispose();
  }

  // ---- 主题 ----

  void _setThemeMode(ThemeMode mode) {
    _c.update(_c.value.copyWith(themeMode: mode));
    setState(() {});
  }

  // ---- 供应商 ----

  void _setProvider(ApiProvider p) {
    var next = _c.value.copyWith(provider: p);
    // 切到预设且尚未选过模型时,默认填入预设的第一个模型。
    final saved = next.currentProvider;
    final presetModels = kProviderPresets[p]!.models;
    if (saved.model.isEmpty && presetModels.isNotEmpty) {
      next = next.withProvider(p, saved.copyWith(model: presetModels.first));
    }
    _c.update(next);
    final cfg = _c.value.currentProvider;
    _baseUrl.text = cfg.baseUrl;
    _apiKey.text = cfg.apiKey;
    _model.text = cfg.model;
    setState(() {
      _models = presetModels;
      _fetchHint = null;
      _testResult = null;
    });
    _scheduleFetch();
  }

  void _updateCurrent(ProviderConfig Function(ProviderConfig) f) {
    _c.update(_c.value.withProvider(_provider, f(_c.value.currentProvider)));
  }

  void _onApiKeyChanged(String v) {
    _updateCurrent((cfg) => cfg.copyWith(apiKey: v));
    setState(() => _testResult = null);
    _scheduleFetch();
  }

  void _onBaseUrlChanged(String v) {
    _updateCurrent((cfg) => cfg.copyWith(baseUrl: v.trim()));
    setState(() => _testResult = null);
    _scheduleFetch();
  }

  void _onModelTextChanged(String v) {
    _updateCurrent((cfg) => cfg.copyWith(model: v.trim()));
    setState(() => _testResult = null);
  }

  void _onModelSelected(String? v) {
    if (v == null) return;
    _model.text = v;
    _updateCurrent((cfg) => cfg.copyWith(model: v));
    setState(() => _testResult = null);
  }

  // ---- 模型拉取 ----

  void _scheduleFetch() {
    _fetchDebounce?.cancel();
    _fetchDebounce = Timer(const Duration(milliseconds: 600), _fetchModels);
  }

  Future<void> _fetchModels() async {
    final cfg = _c.value.online;
    if (cfg.baseUrl.isEmpty || cfg.apiKey.isEmpty) return;
    setState(() {
      _fetching = true;
      _fetchHint = null;
    });
    final list = await widget.fetchModels(cfg);
    if (!mounted) return;
    setState(() {
      _fetching = false;
      if (list.isNotEmpty) {
        _models = list;
        _fetchHint = '已更新可用模型(${list.length})';
      } else {
        _fetchHint = '拉取失败,使用内置列表';
      }
    });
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

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final s = _c.value;
    return Dialog(
      backgroundColor: c.bg,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: c.overlay),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const SizedBox(width: 32),
                  Expanded(
                    child: Text('设置',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w600)),
                  ),
                  IconButton(
                    key: const Key('settingsClose'),
                    icon: Icon(Icons.close, color: c.subtext, size: 18),
                    onPressed: _close,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _sectionLabel(c, '外观'),
                      _themeSegmented(c, s.themeMode),
                      const SizedBox(height: 24),
                      _sectionLabel(c, '在线 API'),
                      _onlineSection(c),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(AppColors c, String text) => Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 8),
        child: Text(text,
            style: TextStyle(color: c.subtext, fontSize: 11, letterSpacing: 0.6)),
      );

  Widget _themeSegmented(AppColors c, ThemeMode mode) {
    Widget seg(String label, ThemeMode m, Key key) {
      final active = mode == m;
      return Expanded(
        child: GestureDetector(
          key: key,
          onTap: () => _setThemeMode(m),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: active ? c.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: active ? c.bg : c.subtext,
                    fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                    fontSize: 13)),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(7)),
      child: Row(children: [
        seg('系统', ThemeMode.system, const Key('themeSystem')),
        seg('浅色', ThemeMode.light, const Key('themeLight')),
        seg('深色', ThemeMode.dark, const Key('themeDark')),
      ]),
    );
  }

  Widget _onlineSection(AppColors c) {
    final isCustom = _provider == ApiProvider.custom;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _labelText(c, '供应商'),
        const SizedBox(height: 6),
        _providerDropdown(c),
        const SizedBox(height: 12),
        if (isCustom) ...[
          _field(c, 'Base URL', _baseUrl, const Key('baseUrlField'),
              hint: 'https://api.openai.com/v1', onChanged: _onBaseUrlChanged),
          const SizedBox(height: 12),
        ],
        _field(c, 'API Key', _apiKey, const Key('apiKeyField'),
            obscure: _obscure,
            onChanged: _onApiKeyChanged,
            suffix: IconButton(
              key: const Key('toggleObscure'),
              icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility,
                  color: c.subtext, size: 18),
              onPressed: () => setState(() => _obscure = !_obscure),
            )),
        const SizedBox(height: 12),
        _labelText(c, '模型'),
        const SizedBox(height: 6),
        isCustom
            ? _field(c, null, _model, const Key('modelField'),
                hint: 'gpt-4o-mini', onChanged: _onModelTextChanged)
            : _modelDropdown(c),
        if (!isCustom && (_fetching || _fetchHint != null)) ...[
          const SizedBox(height: 6),
          Row(children: [
            if (_fetching)
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 1.5, color: c.accent),
              ),
            if (_fetching) const SizedBox(width: 6),
            Text(_fetching ? '正在获取模型列表…' : _fetchHint!,
                style: TextStyle(color: c.subtext, fontSize: 11)),
          ]),
        ],
        const SizedBox(height: 16),
        Row(children: [
          ElevatedButton(
            key: const Key('testConnectionButton'),
            onPressed: _testing ? null : _runTest,
            style: ElevatedButton.styleFrom(
                backgroundColor: c.overlay, foregroundColor: c.text, elevation: 0),
            child: _testing
                ? SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: c.accent))
                : const Text('测试连接'),
          ),
          const SizedBox(width: 12),
          if (_testResult != null)
            Expanded(
              child: Text(
                '${_testResult!.ok ? '✓ ' : '✗ '}${_testResult!.message}',
                style: TextStyle(color: _testResult!.ok ? c.green : c.red, fontSize: 12),
              ),
            ),
        ]),
        const SizedBox(height: 16),
        Text('🔒 各供应商 API Key 仅保存在本机钥匙串(Keychain),切换无需重填,绝不上传',
            style: TextStyle(color: c.subtext, fontSize: 11)),
      ],
    );
  }

  Widget _providerDropdown(AppColors c) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.overlay),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<ApiProvider>(
          key: const Key('providerDropdown'),
          value: _provider,
          isExpanded: true,
          dropdownColor: c.surface,
          style: TextStyle(color: c.text, fontSize: 14),
          icon: Icon(Icons.expand_more, color: c.subtext),
          items: [
            for (final p in ApiProvider.values)
              DropdownMenuItem(value: p, child: Text(kProviderPresets[p]!.label)),
          ],
          onChanged: (p) {
            if (p != null) _setProvider(p);
          },
        ),
      ),
    );
  }

  Widget _modelDropdown(AppColors c) {
    final current = _c.value.currentProvider.model;
    final options = <String>[
      ..._models,
      if (current.isNotEmpty && !_models.contains(current)) current,
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.overlay),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          key: const Key('modelDropdown'),
          value: current.isEmpty ? null : current,
          isExpanded: true,
          dropdownColor: c.surface,
          hint: Text('请选择模型', style: TextStyle(color: c.subtext, fontSize: 14)),
          style: TextStyle(color: c.text, fontSize: 14),
          icon: Icon(Icons.expand_more, color: c.subtext),
          items: [
            for (final m in options) DropdownMenuItem(value: m, child: Text(m)),
          ],
          onChanged: _onModelSelected,
        ),
      ),
    );
  }

  Widget _labelText(AppColors c, String label) =>
      Text(label, style: TextStyle(color: c.subtext, fontSize: 11, letterSpacing: 0.6));

  Widget _field(AppColors c, String? label, TextEditingController controller, Key key,
      {String? hint, bool obscure = false, Widget? suffix, ValueChanged<String>? onChanged}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) ...[
          _labelText(c, label),
          const SizedBox(height: 6),
        ],
        TextField(
          key: key,
          controller: controller,
          obscureText: obscure,
          onChanged: onChanged,
          style: TextStyle(color: c.text, fontSize: 14),
          decoration: InputDecoration(
            isDense: true,
            hintText: hint,
            hintStyle: TextStyle(color: c.subtext),
            filled: true,
            fillColor: c.surface,
            suffixIcon: suffix,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(color: c.overlay),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(color: c.accent),
            ),
          ),
        ),
      ],
    );
  }
}

