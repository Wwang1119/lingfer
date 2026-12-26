import Flutter
import UIKit

/// Present in the Flutter view's scene. The original always stays in the old shelf.
final class LegacyExportPlugin: NSObject, FlutterPlugin, UIDocumentPickerDelegate,
  UIAdaptivePresentationControllerDelegate
{
  private let registrar: FlutterPluginRegistrar
  private var active: UIDocumentPickerViewController?
  private var completion: FlutterResult?

  init(registrar: FlutterPluginRegistrar) {
    self.registrar = registrar
    super.init()
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    let plugin = LegacyExportPlugin(registrar: registrar)
    let channel = FlutterMethodChannel(name: "lingfer/legacy_export", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(plugin, channel: channel)
    registrar.publish(plugin)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "saveCopy" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard active == nil else {
      result(FlutterError(code: "busy", message: "正在保存另一份文件", details: nil))
      return
    }
    let fm = FileManager.default
    guard let args = call.arguments as? [String: Any],
      let folder = args["folder"] as? String, let leaf = args["leaf"] as? String,
      let size = args["size"] as? NSNumber, let modified = args["modified"] as? NSNumber,
      let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
      let documents = fm.urls(for: .documentDirectory, in: .userDomainMask).first,
      let file = LegacyOriginal(
        folder: folder, leaf: leaf, size: size.int64Value, modified: modified.int64Value
      ).checked(support: support, documents: documents),
      let host = registrar.viewController,
      host.viewIfLoaded?.window != nil, host.presentedViewController == nil,
      !host.isBeingDismissed
    else {
      result(FlutterError(code: "unavailable", message: "无法打开原文件或保存位置", details: nil))
      return
    }
    let picker = UIDocumentPickerViewController(forExporting: [file], asCopy: true)
    active = picker
    completion = result
    picker.delegate = self
    picker.presentationController?.delegate = self
    host.present(picker, animated: true)
  }

  private func finish(_ controller: UIViewController, saved: Bool) {
    guard controller === active else { return }
    let callback = completion
    active = nil
    completion = nil
    callback?(saved)
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    finish(controller, saved: !urls.isEmpty)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finish(controller, saved: false)
  }

  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    finish(presentationController.presentedViewController, saved: false)
  }

  func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    completion = nil
    active?.dismiss(animated: false)
    active = nil
  }
}
