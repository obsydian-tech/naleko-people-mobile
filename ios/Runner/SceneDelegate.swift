import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  // The app was closed and an alert was tapped: Apple may give the tap only
  // here. The notification delegate can also fire for the same tap; Dart drops
  // the second copy.
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    // Flutter does not start properly without this.
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    if let response = connectionOptions.notificationResponse {
      AlertBridge.shared.deliver(response)
    }
  }
}
