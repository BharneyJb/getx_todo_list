import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // This has to be set by now to hear about a reminder that opened the app.
    UNUserNotificationCenter.current().delegate = Reminders.shared
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    Reminders.shared.connect(to: engineBridge.applicationRegistrar.messenger())
    Device.shared.connect(to: engineBridge.applicationRegistrar.messenger())
  }
}
