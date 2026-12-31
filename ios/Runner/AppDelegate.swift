import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// The app is waiting for Apple's answer to "give me an alert code".
  private var pendingRegister: FlutterResult?
  private let alertPresenter = AlertPresenter()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = alertPresenter
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let push = FlutterMethodChannel(
      name: "com.naleko.peopleMobile/push",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    push.setMethodCallHandler { [weak self] call, result in
      guard call.method == "register" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.register(result)
    }
  }

  private func register(_ result: @escaping FlutterResult) {
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) {
      [weak self] granted, _ in
      DispatchQueue.main.async {
        guard let self = self else { return }
        guard granted else {
          result(FlutterError(code: "refused", message: nil, details: nil))
          return
        }
        self.pendingRegister?(FlutterError(code: "replaced", message: nil, details: nil))
        self.pendingRegister = result
        UIApplication.shared.registerForRemoteNotifications()
      }
    }
  }

  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    pendingRegister?(deviceToken.map { String(format: "%02x", $0) }.joined())
    pendingRegister = nil
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }

  override func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    pendingRegister?(
      FlutterError(code: "failed", message: error.localizedDescription, details: nil))
    pendingRegister = nil
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
  }
}

/// Shows an alert even while the app is open; iPhone hides it otherwise.
private final class AlertPresenter: NSObject, UNUserNotificationCenterDelegate {
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .list, .sound])
  }
}
