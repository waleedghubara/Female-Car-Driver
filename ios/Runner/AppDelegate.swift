import UIKit
import Flutter
import FirebaseCore
import GoogleMaps
import flutter_downloader

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let mapsApiKey = Bundle.main.object(forInfoDictionaryKey: "GMSApiKey") as? String,
       !mapsApiKey.isEmpty,
       !mapsApiKey.contains("YOUR_"),
       !mapsApiKey.contains("$(") {
      GMSServices.provideAPIKey(mapsApiKey)
    }
    if FirebaseApp.app() == nil,
       Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
      FirebaseApp.configure()
    }
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // UIScene lifecycle: plugins must be registered once the implicit Flutter
  // engine exists so iOS 26+/Xcode latest never crashes with
  // NoSceneLifecycleAdoption or launches without a FlutterViewController.
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    FlutterDownloaderPlugin.setPluginRegistrantCallback(registerPlugins)
  }
}

private func registerPlugins(registry: FlutterPluginRegistry) {
  if !registry.hasPlugin("FlutterDownloaderPlugin"),
     let registrar = registry.registrar(forPlugin: "FlutterDownloaderPlugin") {
    FlutterDownloaderPlugin.register(with: registrar)
  }
}
