import CryptoKit
import Flutter
import LocalAuthentication
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// The app is waiting for Apple's answer to "give me the phone's code".
  private var pendingToken: FlutterResult?
  private let alertPresenter = AlertPresenter()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Must be set before the app finishes launching, or a tap on an alert
    // that starts the app is lost.
    UNUserNotificationCenter.current().delegate = alertPresenter
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "com.naleko.peopleMobile/push",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    AlertBridge.shared.channel = channel
    // HR's PDF preview, in memory only (NH-566).
    PdfPreviewBridge.shared.register(messenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }

    // Which faces and fingerprints are set up (NH-559). Swift only reports;
    // Dart decides what a change means.
    let faces = FlutterMethodChannel(
      name: "com.naleko.peopleMobile/faces",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    faces.setMethodCallHandler { call, result in
      guard call.method == "faceSet" else {
        result(FlutterMethodNotImplemented)
        return
      }
      DispatchQueue.main.async { result(AppDelegate.faceSet()) }
    }
  }

  /// "none": no face or fingerprint is set up, or the phone has no passcode.
  /// "notNow": the phone cannot say right now (too many tries, Face ID off for
  /// the app, no such hardware). Otherwise a SHA-256 of the phone's own marker
  /// of the face set, which changes when a face or fingerprint is added or
  /// removed. It asks for nothing and shows nothing. The raw marker never
  /// leaves this function.
  private static func faceSet() -> String {
    let context = LAContext()
    var error: NSError?
    guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
    else {
      if let error = error,
        let code = LAError.Code(rawValue: error.code),
        code == .biometryNotEnrolled || code == .passcodeNotSet
      {
        return "none"
      }
      return "notNow"
    }
    guard let state = context.evaluatedPolicyDomainState else { return "notNow" }
    return SHA256.hash(data: state).map { String(format: "%02x", $0) }.joined()
  }

  /// Swift does no choosing: it answers what Dart asks and passes things on.
  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let center = UNUserNotificationCenter.current()
    switch call.method {
    case "status":
      center.getNotificationSettings { settings in
        DispatchQueue.main.async { result(AppDelegate.word(settings.authorizationStatus)) }
      }
    case "ask":
      // Alerts and sound only: no number on the icon.
      center.requestAuthorization(options: [.alert, .sound]) { _, _ in
        center.getNotificationSettings { settings in
          DispatchQueue.main.async { result(AppDelegate.word(settings.authorizationStatus)) }
        }
      }
    case "token":
      DispatchQueue.main.async {
        // A newer question replaces an older one that never got an answer.
        self.pendingToken?(nil)
        self.pendingToken = result
        UIApplication.shared.registerForRemoteNotifications()
      }
    case "stop":
      DispatchQueue.main.async {
        UIApplication.shared.unregisterForRemoteNotifications()
        result(nil)
      }
    case "clearShown":
      center.removeAllDeliveredNotifications()
      result(nil)
    case "openSettings":
      DispatchQueue.main.async {
        if let url = URL(string: UIApplication.openSettingsURLString) {
          UIApplication.shared.open(url)
        }
        result(nil)
      }
    case "takeTaps":
      result(AlertBridge.shared.takeTaps())
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func word(_ status: UNAuthorizationStatus) -> String {
    switch status {
    case .notDetermined: return "notAsked"
    case .denied: return "off"
    default: return "on"
    }
  }

  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    let token = deviceToken.map { String(format: "%02x", $0) }.joined()
    #if DEBUG
      let service = "test"
    #else
      let service = "live"
    #endif
    if let waiting = pendingToken {
      waiting(["token": token, "service": service])
      pendingToken = nil
    } else {
      // Apple handed over a code nobody asked for: tell the app.
      AlertBridge.shared.channel?.invokeMethod("newToken", arguments: nil)
    }
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }

  override func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    pendingToken?(nil)
    pendingToken = nil
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
  }
}

/// Hands every tap on an alert to Dart, in order, once. Until Dart is ready
/// they wait here in memory (at most 10). The alert's own words are never read.
final class AlertBridge {
  static let shared = AlertBridge()

  var channel: FlutterMethodChannel?
  private var ready = false
  private var waiting: [[String: Any]] = []

  /// Called from both places a tap can arrive: the notification delegate, and
  /// the scene's start-up options when the app was closed. One tap can come
  /// through both; Dart drops the second copy by the alert's id.
  func deliver(_ response: UNNotificationResponse) {
    let request = response.notification.request
    var data: [String: String] = [:]
    for (key, value) in request.content.userInfo {
      guard let name = key as? String, name != "aps", data.count < 10 else { continue }
      if let text = value as? String { data[name] = String(text.prefix(200)) }
    }
    let action: String
    switch response.actionIdentifier {
    case UNNotificationDefaultActionIdentifier: action = "default"
    case UNNotificationDismissActionIdentifier: action = "dismiss"
    default: action = "other"
    }
    let tap: [String: Any] = ["id": request.identifier, "action": action, "data": data]
    DispatchQueue.main.async {
      if self.ready, let channel = self.channel {
        channel.invokeMethod("tapped", arguments: tap)
      } else {
        if self.waiting.count >= 10 { self.waiting.removeFirst() }
        self.waiting.append(tap)
      }
    }
  }

  /// Dart is ready: everything that waited, once; later taps go straight over.
  func takeTaps() -> [[String: Any]] {
    ready = true
    let taps = waiting
    waiting = []
    return taps
  }

  func arrived() {
    channel?.invokeMethod("arrived", arguments: nil)
  }
}

/// Shows an alert even while the app is open, and passes on every tap.
private final class AlertPresenter: NSObject, UNUserNotificationCenterDelegate {
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    AlertBridge.shared.arrived()
    completionHandler([.banner, .list, .sound])
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    AlertBridge.shared.deliver(response)
    // Apple's "done" block, every time.
    completionHandler()
  }
}
