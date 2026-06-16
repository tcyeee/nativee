import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 与 macOS 窗口外观同步的极小端口:把当前亮度推给原生,
/// 使透明标题栏(顶部拖拽栏)与正文配色一致。
class WindowChrome {
  static const _channel = MethodChannel('nativee/window');

  /// 推送亮度;仅 macOS 桌面端生效,其它平台/测试环境静默忽略。
  static Future<void> setBrightness(Brightness brightness) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.macOS) return;
    try {
      await _channel.invokeMethod(
          'setBrightness', brightness == Brightness.light ? 'light' : 'dark');
    } on MissingPluginException {
      // 无原生实现(如测试)时忽略。
    }
  }
}
