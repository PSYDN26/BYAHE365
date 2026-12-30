import DeviceCheck
import Flutter
import UIKit
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ByaheVision") {
      ByaheVision.register(registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ByaheDevice") {
      ByaheDevice.register(registrar.messenger())
    }
  }
}

/// Finds faces and reads text in one photo, ON THE PHONE, with Apple Vision.
/// It does not recognize people. Dart side: feature_profile, ios_vision.dart.
/// The same code is in apps/customer and apps/partner.
enum ByaheVision {
  static func register(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "byahe365/vision", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "scan", let args = call.arguments as? [String: Any],
        let path = args["path"] as? String
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      let text = args["text"] as? Bool ?? false
      let face = args["face"] as? Bool ?? false
      DispatchQueue.global(qos: .userInitiated).async {
        let answer = scan(path: path, text: text, face: face)
        DispatchQueue.main.async { result(answer) }
      }
    }
  }

  private static func scan(path: String, text: Bool, face: Bool) -> Any {
    guard let photo = UIImage(contentsOfFile: path), let cg = photo.cgImage else {
      return FlutterError(code: "unreadable", message: nil, details: nil)
    }
    // Size as the person sees it.
    let width = photo.size.width * photo.scale
    let height = photo.size.height * photo.scale
    let faces = VNDetectFaceRectanglesRequest()
    let words = VNRecognizeTextRequest()
    words.recognitionLevel = .accurate
    words.usesLanguageCorrection = false
    var requests: [VNRequest] = []
    if face { requests.append(faces) }
    if text { requests.append(words) }
    do {
      try VNImageRequestHandler(cgImage: cg, orientation: orientation(photo.imageOrientation))
        .perform(requests)
    } catch {
      return FlutterError(code: "vision", message: error.localizedDescription, details: nil)
    }
    let found: [[String: Double]] = (faces.results ?? []).map { f in
      let b = f.boundingBox  // 0..1, measured from the bottom left.
      return [
        "left": Double(b.minX * width),
        "top": Double((1 - b.maxY) * height),
        "width": Double(b.width * width),
        "height": Double(b.height * height),
        "yaw": (f.yaw?.doubleValue ?? 0) * 180 / .pi,
      ]
    }
    let lines = (words.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    return [
      "width": Double(width), "height": Double(height),
      "faces": found, "text": lines.joined(separator: "\n"),
    ] as [String: Any]
  }

  private static func orientation(_ o: UIImage.Orientation) -> CGImagePropertyOrientation {
    switch o {
    case .up: return .up
    case .down: return .down
    case .left: return .left
    case .right: return .right
    case .upMirrored: return .upMirrored
    case .downMirrored: return .downMirrored
    case .leftMirrored: return .leftMirrored
    case .rightMirrored: return .rightMirrored
    @unknown default: return .up
    }
  }
}

/// Asks Apple (App Attest) to sign that this is a real iPhone with this app
/// (B365-089). The server checks the answer. Dart side: packages/byahe_device.
/// The same code is in apps/customer and apps/partner.
enum ByaheDevice {
  static func register(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "byahe365/device", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "proof", let args = call.arguments as? [String: Any],
        let text = args["hash"] as? String, let hash = bytes(text)
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard #available(iOS 14.0, *) else {
        result(FlutterError(code: "old_ios", message: nil, details: nil))
        return
      }
      let service = DCAppAttestService.shared
      guard service.isSupported else {
        result(FlutterError(code: "not_supported", message: nil, details: nil))
        return
      }
      service.generateKey { key, error in
        guard let key = key else { return answer(result, failure(error)) }
        service.attestKey(key, clientDataHash: hash) { attestation, error in
          guard let attestation = attestation else { return answer(result, failure(error)) }
          answer(result, ["key": key, "token": attestation.base64EncodedString()])
        }
      }
    }
  }

  private static func answer(_ result: @escaping FlutterResult, _ value: Any) {
    DispatchQueue.main.async { result(value) }
  }

  private static func failure(_ error: Error?) -> FlutterError {
    FlutterError(code: "apple_\((error as NSError?)?.code ?? -1)", message: nil, details: nil)
  }

  private static func bytes(_ text: String) -> Data? {
    let plain = text.replacingOccurrences(of: "-", with: "+")
      .replacingOccurrences(of: "_", with: "/")
    return Data(base64Encoded: plain + String(repeating: "=", count: (4 - plain.count % 4) % 4))
  }
}
