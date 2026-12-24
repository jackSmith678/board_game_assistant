import Flutter
import Network
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var probe: NWBrowser?

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "host_app/device", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "awake":
        UIApplication.shared.isIdleTimerDisabled = call.arguments as? Bool ?? false
        result(nil)
      case "probe":
        self?.checkNetwork(result)
      case "settings":
        UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // Only run an explicit, time-limited diagnostic. No discovery results are stored.
  private func checkNetwork(_ result: @escaping FlutterResult) {
    guard probe == nil else { result("unknown"); return }
    let browser = NWBrowser(for: .bonjour(type: "_boardgame._tcp", domain: nil), using: .tcp)
    probe = browser
    let finish: (String) -> Void = { [weak self, weak browser] status in
      guard let self, let browser, self.probe === browser else { return }
      self.probe = nil
      browser.stateUpdateHandler = nil
      browser.cancel()
      result(status)
    }
    browser.stateUpdateHandler = { state in
      switch state {
      case .ready:
        finish("ready")
      case .waiting(let error), .failed(let error):
        if case .dns(let code) = error, code == -65570 {
          finish("denied")  // kDNSServiceErr_PolicyDenied
        } else if case .failed = state {
          finish("unknown")
        }
      default: break
      }
    }
    browser.start(queue: .main)
    DispatchQueue.main.asyncAfter(deadline: .now() + 15) { finish("unknown") }
  }
}
