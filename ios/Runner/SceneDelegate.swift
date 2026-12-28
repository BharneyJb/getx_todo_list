import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    open(connectionOptions.urlContexts)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: URLContexts)
    open(URLContexts)
  }

  /// Plans that other apps open with this one.
  private func open(_ contexts: Set<UIOpenURLContext>) {
    if let url = contexts.first?.url, url.isFileURL { Device.shared.open(url) }
  }
}
