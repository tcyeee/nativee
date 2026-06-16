import 'package:flutter/material.dart';

/// 语义化配色,作为 ThemeExtension 注入主题,使全部 UI 颜色随明暗主题切换而重建。
/// 取代了此前散落在各页面的硬编码 const 颜色。
@immutable
class AppColors extends ThemeExtension<AppColors> {
  final Color bg;
  final Color surface;
  final Color overlay;
  final Color text;
  final Color subtext;
  final Color accent;
  final Color green;
  final Color yellow;
  final Color red;

  const AppColors({
    required this.bg,
    required this.surface,
    required this.overlay,
    required this.text,
    required this.subtext,
    required this.accent,
    required this.green,
    required this.yellow,
    required this.red,
  });

  /// Catppuccin Mocha(深色)。
  static const mocha = AppColors(
    bg: Color(0xFF1e1e2e),
    surface: Color(0xFF181825),
    overlay: Color(0xFF313244),
    text: Color(0xFFcdd6f4),
    subtext: Color(0xFF6c7086),
    accent: Color(0xFF89b4fa),
    green: Color(0xFFa6e3a1),
    yellow: Color(0xFFf9e2af),
    red: Color(0xFFf38ba8),
  );

  /// Catppuccin Latte(浅色)。
  static const latte = AppColors(
    bg: Color(0xFFeff1f5),
    surface: Color(0xFFe6e9ef),
    overlay: Color(0xFFccd0da),
    text: Color(0xFF4c4f69),
    subtext: Color(0xFF8c8fa1),
    accent: Color(0xFF1e66f5),
    green: Color(0xFF40a02b),
    yellow: Color(0xFFdf8e1d),
    red: Color(0xFFd20f39),
  );

  static AppColors of(BuildContext context) => Theme.of(context).extension<AppColors>()!;

  @override
  AppColors copyWith({
    Color? bg,
    Color? surface,
    Color? overlay,
    Color? text,
    Color? subtext,
    Color? accent,
    Color? green,
    Color? yellow,
    Color? red,
  }) =>
      AppColors(
        bg: bg ?? this.bg,
        surface: surface ?? this.surface,
        overlay: overlay ?? this.overlay,
        text: text ?? this.text,
        subtext: subtext ?? this.subtext,
        accent: accent ?? this.accent,
        green: green ?? this.green,
        yellow: yellow ?? this.yellow,
        red: red ?? this.red,
      );

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      overlay: Color.lerp(overlay, other.overlay, t)!,
      text: Color.lerp(text, other.text, t)!,
      subtext: Color.lerp(subtext, other.subtext, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      green: Color.lerp(green, other.green, t)!,
      yellow: Color.lerp(yellow, other.yellow, t)!,
      red: Color.lerp(red, other.red, t)!,
    );
  }
}

ThemeData _buildTheme(AppColors c, Brightness brightness) => ThemeData(
      brightness: brightness,
      scaffoldBackgroundColor: c.bg,
      // InkRipple 不依赖 InkSparkle 的片元着色器(其资源在测试环境无法解码)。
      splashFactory: InkRipple.splashFactory,
      colorScheme: ColorScheme.fromSeed(
        seedColor: c.accent,
        brightness: brightness,
      ).copyWith(surface: c.surface, primary: c.accent),
      extensions: [c],
    );

ThemeData buildDarkTheme() => _buildTheme(AppColors.mocha, Brightness.dark);
ThemeData buildLightTheme() => _buildTheme(AppColors.latte, Brightness.light);
