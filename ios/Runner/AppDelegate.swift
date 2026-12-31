import AVFoundation
import Flutter
import UIKit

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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "StikioWhatsApp") {
      StikioWhatsApp.register(messenger: registrar.messenger())
      StikioVideo.register(messenger: registrar.messenger())
    }
  }
}

/// Envoi d'un pack de stickers à WhatsApp sur iPhone.
///
/// Méthode « Sticker pack interoperability » de WhatsApp : le pack (JSON) est
/// posé dans le presse-papiers sous le type `net.whatsapp.third-party.sticker-pack`,
/// puis WhatsApp est ouvert sur `whatsapp://stickerPack`.
enum StikioWhatsApp {
  private static let pasteboardType = "net.whatsapp.third-party.sticker-pack"
  private static let whatsAppURL = "whatsapp://stickerPack"
  private static let appStoreLink = "https://apps.apple.com/app/id6847040111"
  private static let playStoreLink = "https://play.google.com/store/apps/details?id=com.capslockdev.stikio"

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.capslockdev.stikio/ios_whatsapp",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "isInstalled":
        guard let url = URL(string: whatsAppURL) else {
          result(false)
          return
        }
        result(UIApplication.shared.canOpenURL(url))
      case "openPage":
        guard let text = call.arguments as? String, let url = URL(string: text),
          url.scheme == "https"
        else {
          result(false)
          return
        }
        UIApplication.shared.open(url, options: [:]) { result($0) }
      case "addStickerPack":
        guard let args = call.arguments as? [String: Any] else {
          result(FlutterError(code: "bad_args", message: "Arguments invalides", details: nil))
          return
        }
        send(args, result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func send(_ args: [String: Any], result: @escaping FlutterResult) {
    guard
      let identifier = args["identifier"] as? String,
      let name = args["name"] as? String,
      let publisher = args["publisher"] as? String,
      let tray = args["tray"] as? FlutterStandardTypedData,
      let items = args["stickers"] as? [[String: Any]]
    else {
      result(FlutterError(code: "bad_args", message: "Pack incomplet", details: nil))
      return
    }

    var stickers: [[String: Any]] = []
    for item in items {
      guard let data = item["data"] as? FlutterStandardTypedData else { continue }
      let emojis = item["emojis"] as? [String] ?? []
      var sticker: [String: Any] = [
        "image_data": data.data.base64EncodedString(),
        "emojis": emojis,
        "accessibility_text": "",
      ]
      // WhatsApp iOS 2.26.48.23 ou plus ; ignoré par les versions d'avant.
      if let sound = item["sound"] as? FlutterStandardTypedData {
        sticker["sound_data"] = sound.data.base64EncodedString()
      }
      stickers.append(sticker)
    }

    var json: [String: Any] = [
      "identifier": identifier,
      "name": name,
      "publisher": publisher,
      "tray_image": tray.data.base64EncodedString(),
      "ios_app_store_link": appStoreLink,
      "android_play_store_link": playStoreLink,
      "stickers": stickers,
    ]
    // Sans cette clé, WhatsApp iOS traite le pack comme statique.
    if args["animated"] as? Bool == true {
      json["animated_sticker_pack"] = true
    }

    guard let payload = try? JSONSerialization.data(withJSONObject: json, options: []) else {
      result(FlutterError(code: "encode_failed", message: "Pack illisible", details: nil))
      return
    }

    // Avant le presse-papiers : inutile d'écraser ce que l'utilisateur a copié.
    guard let url = URL(string: whatsAppURL), UIApplication.shared.canOpenURL(url) else {
      result(FlutterError(code: "not_installed", message: "WhatsApp n'est pas installé", details: nil))
      return
    }

    UIPasteboard.general.setItems(
      [[pasteboardType: payload]],
      options: [
        UIPasteboard.OptionsKey.localOnly: true,
        UIPasteboard.OptionsKey.expirationDate: Date(timeIntervalSinceNow: 60),
      ]
    )

    UIApplication.shared.open(url, options: [:]) { opened in
      result(opened)
    }
  }
}

/// Lecture des vidéos sur iPhone : équivalent de `getVideoInfo` et
/// `extractVideoFrames` côté Android (même canal, mêmes réponses).
enum StikioVideo {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "com.sonsticker/whatsapp", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      if StikioSound.handle(call, result) { return }
      guard call.method == "getVideoInfo" || call.method == "extractVideoFrames" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let args = call.arguments as? [String: Any], let path = args["path"] as? String else {
        result(FlutterError(code: "INVALID_PATH", message: "Missing video path", details: nil))
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        let reply: Any
        if call.method == "getVideoInfo" {
          reply = info(asset)
        } else {
          reply = frames(asset, args)
        }
        DispatchQueue.main.async { result(reply) }
      }
    }
  }

  private static func info(_ asset: AVURLAsset) -> Any {
    guard let track = asset.tracks(withMediaType: .video).first else {
      return FlutterError(code: "VIDEO_INFO_ERROR", message: "Vidéo illisible", details: nil)
    }
    let transform = track.preferredTransform
    let degrees = Int((atan2(Double(transform.b), Double(transform.a)) * 180 / Double.pi).rounded())
    // Durée inconnue = NaN, et Int(NaN) ferait planter l'appli.
    let seconds = CMTimeGetSeconds(asset.duration)
    let values: [String: Int] = [
      "durationMs": seconds.isFinite ? Int(seconds * 1000) : 0,
      "width": Int(abs(track.naturalSize.width)),
      "height": Int(abs(track.naturalSize.height)),
      "rotation": (degrees + 360) % 360,
    ]
    return values
  }

  private static func frames(_ asset: AVURLAsset, _ args: [String: Any]) -> Any {
    let times = (args["times"] as? [NSNumber] ?? []).prefix(120)
    let maxSize = (args["maxSize"] as? NSNumber)?.doubleValue ?? 512
    let quality = (args["quality"] as? NSNumber)?.doubleValue ?? 90
    let keyframes = args["keyframes"] as? Bool ?? false

    let generator = AVAssetImageGenerator(asset: asset)
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = CGSize(width: maxSize, height: maxSize)

    var images: [FlutterStandardTypedData] = []
    for time in times {
      // Chaque image décodée est libérée avant de passer à la suivante.
      autoreleasepool {
        let at = CMTime(value: time.int64Value, timescale: 1000)
        // Image exacte, sauf pour les vignettes d'une longue vidéo.
        let tolerance = keyframes ? CMTime.positiveInfinity : CMTime.zero
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance
        var image = try? generator.copyCGImage(at: at, actualTime: nil)
        if image == nil {
          // Tout au bout de la vidéo : l'image la plus proche suffit.
          generator.requestedTimeToleranceBefore = .positiveInfinity
          generator.requestedTimeToleranceAfter = .positiveInfinity
          image = try? generator.copyCGImage(at: at, actualTime: nil)
        }
        if let cg = image,
          let jpeg = UIImage(cgImage: cg).jpegData(compressionQuality: CGFloat(quality / 100))
        {
          images.append(FlutterStandardTypedData(bytes: jpeg))
        }
      }
    }
    if images.isEmpty {
      return FlutterError(code: "FRAME_EXTRACT_ERROR", message: "Aucune image lue", details: nil)
    }
    return images
  }
}
