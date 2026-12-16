import Flutter
import UIKit

/// With `UIApplicationSceneManifest` enabled, iOS delivers "Open in 语渡" / WeChat
/// "用其他应用打开" file URLs only through the scene callbacks below:
/// - cold start: `scene(_:willConnectTo:options:)` → `connectionOptions.urlContexts`
/// - warm start: `scene(_:openURLContexts:)`
/// `AppDelegate.application(_:open:options:)` is never invoked in this configuration.
class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    for ctx in connectionOptions.urlContexts where ctx.url.isFileURL {
      IncomingFileBridge.handleOpenURL(ctx.url)
    }
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    let fileContexts = URLContexts.filter { $0.url.isFileURL }
    for ctx in fileContexts {
      IncomingFileBridge.handleOpenURL(ctx.url)
    }
    let others = URLContexts.subtracting(fileContexts)
    if !others.isEmpty {
      super.scene(scene, openURLContexts: others)
    }
  }
}
