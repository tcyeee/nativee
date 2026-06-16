import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(
      NSRect(
        x: windowFrame.origin.x,
        y: windowFrame.origin.y,
        width: 1120,
        height: 960
      ),
      display: true
    )
    self.minSize = NSSize(width: 400, height: 360)
    self.title = "Nativee"
    self.titlebarAppearsTransparent = true
    // 初始用深色;Flutter 启动后会通过 nativee/window 通道按当前主题校正。
    applyBrightness("dark")
    RegisterGeneratedPlugins(registry: flutterViewController)

    // 标题栏跟随 Flutter 主题:Dart 侧在主题(系统/浅/深)变化时推送亮度。
    let windowChannel = FlutterMethodChannel(
      name: "nativee/window",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    windowChannel.setMethodCallHandler { [weak self] call, result in
      if call.method == "setBrightness", let value = call.arguments as? String {
        self?.applyBrightness(value)
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    super.awakeFromNib()
  }

  /// 把窗口背景与外观切到指定亮度,使透明标题栏与正文配色一致。
  /// 颜色取自 AppColors.mocha.bg / latte.bg。
  private func applyBrightness(_ brightness: String) {
    if brightness == "light" {
      self.backgroundColor = NSColor(
        red: 0xef / 255.0, green: 0xf1 / 255.0, blue: 0xf5 / 255.0, alpha: 1.0)
      self.appearance = NSAppearance(named: .aqua)
    } else {
      self.backgroundColor = NSColor(
        red: 0x1e / 255.0, green: 0x1e / 255.0, blue: 0x2e / 255.0, alpha: 1.0)
      self.appearance = NSAppearance(named: .darkAqua)
    }
  }
}
