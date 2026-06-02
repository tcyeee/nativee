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
        width: 560,
        height: 480
      ),
      display: true
    )
    self.minSize = NSSize(width: 400, height: 360)
    self.title = "Nativee"
    self.titlebarAppearsTransparent = true
    self.backgroundColor = NSColor(red: 0x1e/255.0, green: 0x1e/255.0, blue: 0x2e/255.0, alpha: 1.0)
    self.appearance = NSAppearance(named: .darkAqua)
    RegisterGeneratedPlugins(registry: flutterViewController)
    let modelChannel = FlutterMethodChannel(
      name: "nativee/model",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    modelChannel.setMethodCallHandler { call, result in
      if call.method == "modelPath" {
        // Split GGUF: return shard 1; llama.cpp auto-loads the rest from the same dir.
        result(Bundle.main.path(forResource: "qwen2.5-7b-instruct-q4_k_m-00001-of-00002", ofType: "gguf"))
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    super.awakeFromNib()
  }
}
