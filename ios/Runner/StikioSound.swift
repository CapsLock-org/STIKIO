import AVFoundation
import Flutter

/// Sons sur iPhone : seulement ce que Dart ne sait pas faire (décoder un
/// fichier, encoder en Opus ou en AAC). Effets, conteneur Ogg et contrôles
/// WhatsApp sont dans lib/services/ios_sound.dart.
enum StikioSound {
  private struct SoundError: Error {
    let message: String
  }

  /// Le convertisseur redemande des données : le son n'est donné qu'une fois.
  private final class Source {
    var fed = false
  }

  private static let methods: Set<String> = [
    "analyzeAudio", "iosDecodeAudio", "iosEncodeOpus", "iosEncodeAac",
    "iosExtractAudio",
  ]

  /// Traite [call] s'il concerne le son ; sinon renvoie faux.
  static func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) -> Bool {
    guard methods.contains(call.method) else { return false }
    let args = call.arguments as? [String: Any] ?? [:]
    let method = call.method
    DispatchQueue.global(qos: .userInitiated).async {
      let reply: Any?
      do {
        switch method {
        case "analyzeAudio": reply = try analyze(args)
        case "iosDecodeAudio": reply = try decodeClip(args)
        case "iosEncodeOpus": reply = try encodeOpus(args)
        case "iosExtractAudio": reply = try extractAudio(args)
        default: reply = try encodeAac(args)
        }
      } catch {
        let text = (error as? SoundError)?.message ?? error.localizedDescription
        reply = FlutterError(code: "IOS_SOUND_ERROR", message: text, details: method)
      }
      DispatchQueue.main.async { result(reply) }
    }
    return true
  }

  // MARK: - Décodage

  /// Décode la piste audio de [path] (son ou vidéo) en mono à [rate] Hz, sur
  /// [startMs, startMs + durationMs]. [sink] reçoit les échantillons par blocs.
  private static func decode(
    _ path: String, startMs: Int64, durationMs: Int64, rate: Double, sink: ([Float]) -> Void
  ) throws {
    let asset = AVURLAsset(
      url: URL(fileURLWithPath: path),
      options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]
    )
    guard let track = asset.tracks(withMediaType: .audio).first else {
      throw SoundError(message: "no_audio_track")
    }
    let reader = try AVAssetReader(asset: asset)
    let settings: [String: Any] = [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVSampleRateKey: rate,
      AVLinearPCMBitDepthKey: 32,
      AVLinearPCMIsFloatKey: true,
      AVLinearPCMIsBigEndianKey: false,
      AVLinearPCMIsNonInterleaved: false,
    ]
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
    output.alwaysCopiesSampleData = false
    guard reader.canAdd(output) else { throw SoundError(message: "unsupported_audio") }
    reader.add(output)
    let start = CMTime(value: startMs, timescale: 1000)
    reader.timeRange = CMTimeRange(
      start: start, duration: CMTime(value: durationMs, timescale: 1000))
    guard reader.startReading() else {
      throw reader.error ?? SoundError(message: "decode_failed")
    }

    while let sample = output.copyNextSampleBuffer() {
      autoreleasepool {
        guard let block = CMSampleBufferGetDataBuffer(sample) else { return }
        var channels = 1
        if let format = CMSampleBufferGetFormatDescription(sample),
          let desc = CMAudioFormatDescriptionGetStreamBasicDescription(format)
        {
          channels = max(1, Int(desc.pointee.mChannelsPerFrame))
        }
        let count = CMBlockBufferGetDataLength(block) / MemoryLayout<Float>.size
        guard count >= channels else { return }
        var data = [Float](repeating: 0, count: count)
        let status = data.withUnsafeMutableBytes { raw -> OSStatus in
          CMBlockBufferCopyDataBytes(
            block, atOffset: 0, dataLength: raw.count, destination: raw.baseAddress!)
        }
        guard status == noErr else { return }

        // Échantillons d'avant le début demandé (amorce AAC, bloc à cheval).
        let early = CMTimeGetSeconds(
          CMTimeSubtract(start, CMSampleBufferGetPresentationTimeStamp(sample)))
        let frames = count / channels
        let skip = early.isFinite && early > 0 ? min(frames, Int((early * rate).rounded())) : 0
        guard skip < frames else { return }

        var mono = [Float](repeating: 0, count: frames - skip)
        for f in skip..<frames {
          var sum: Float = 0
          for c in 0..<channels { sum += data[f * channels + c] }
          mono[f - skip] = sum / Float(channels)
        }
        sink(mono)
      }
    }
    if reader.status == .failed {
      throw reader.error ?? SoundError(message: "decode_failed")
    }
  }

  private static func decodeClip(_ args: [String: Any]) throws -> Any? {
    guard let path = args["path"] as? String else { throw SoundError(message: "missing_path") }
    let rate = (args["rate"] as? NSNumber)?.doubleValue ?? 44100
    let startMs = max(0, (args["startMs"] as? NSNumber)?.int64Value ?? 0)
    let durationMs = min(60000, max(1, (args["durationMs"] as? NSNumber)?.int64Value ?? 10000))
    var samples: [Float] = []
    try decode(path, startMs: startMs, durationMs: durationMs, rate: rate) {
      samples.append(contentsOf: $0)
    }
    let limit = Int(Double(durationMs) * rate / 1000)
    if samples.count > limit { samples.removeLast(samples.count - limit) }
    return FlutterStandardTypedData(float32: samples.withUnsafeBytes { Data($0) })
  }

  // MARK: - Son d'une vidéo

  /// Écrit toute la piste son de la vidéo [path] dans [output] (.m4a), sans la
  /// charger en mémoire : une longue vidéo passe aussi.
  private static func extractAudio(_ args: [String: Any]) throws -> Any? {
    guard let path = args["path"] as? String, let output = args["output"] as? String else {
      throw SoundError(message: "missing_path")
    }
    let asset = AVURLAsset(url: URL(fileURLWithPath: path))
    // La piste ne garde pas la vidéo ouverte : on la retient jusqu'au bout.
    return try withExtendedLifetime(asset) { () throws -> Any? in
      guard let track = asset.tracks(withMediaType: .audio).first else {
        throw SoundError(message: "no_audio_track")
      }
      let sound = AVMutableComposition()
      guard
        let copy = sound.addMutableTrack(
          withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
      else { throw SoundError(message: "unsupported_audio") }
      try copy.insertTimeRange(track.timeRange, of: track, at: .zero)
      guard
        let export = AVAssetExportSession(
          asset: sound, presetName: AVAssetExportPresetAppleM4A)
      else { throw SoundError(message: "unsupported_audio") }
      export.outputURL = URL(fileURLWithPath: output)
      export.outputFileType = .m4a
      // Déjà hors du fil principal (voir handle) : attendre ici ne bloque rien.
      let done = DispatchSemaphore(value: 0)
      export.exportAsynchronously { done.signal() }
      done.wait()
      guard export.status == .completed else {
        throw export.error ?? SoundError(message: "export_failed")
      }
      return true
    }
  }

  // MARK: - Analyse

  /// Durée + crêtes normalisées (0..1) pour dessiner la forme d'onde.
  /// `probe` : durée annoncée par le fichier, sans rien décoder.
  /// `durationMs` : seul ce passage est lu, et ses crêtes restent brutes.
  private static func analyze(_ args: [String: Any]) throws -> Any? {
    guard let path = args["path"] as? String else { throw SoundError(message: "missing_path") }
    if (args["probe"] as? NSNumber)?.boolValue == true {
      let asset = AVURLAsset(url: URL(fileURLWithPath: path))
      guard !asset.tracks(withMediaType: .audio).isEmpty else {
        throw SoundError(message: "no_audio_track")
      }
      let seconds = CMTimeGetSeconds(asset.duration)
      return ["durationMs": seconds.isFinite ? Int(seconds * 1000) : 0]
    }
    let buckets = min(4000, max(1, (args["buckets"] as? NSNumber)?.intValue ?? 80))
    let startMs = max(0, (args["startMs"] as? NSNumber)?.int64Value ?? 0)
    let partMs = max(0, (args["durationMs"] as? NSNumber)?.int64Value ?? 0)
    let rate = 44100
    // Une crête par bloc de 10 ms : quelques Ko même pour une chanson entière.
    var blocks: [Float] = []
    var peak: Float = 0
    var inBlock = 0
    var total = 0
    try decode(
      path, startMs: startMs, durationMs: partMs > 0 ? partMs : 600_000, rate: Double(rate)
    ) { chunk in
      for v in chunk {
        peak = max(peak, abs(v))
        inBlock += 1
        if inBlock == rate / 100 {
          blocks.append(peak)
          peak = 0
          inBlock = 0
        }
      }
      total += chunk.count
    }
    if inBlock > 0 { blocks.append(peak) }

    var peaks = [Double](repeating: 0, count: buckets)
    if !blocks.isEmpty {
      for i in 0..<buckets {
        let from = i * blocks.count / buckets
        let to = min(blocks.count, max(from + 1, (i + 1) * blocks.count / buckets))
        peaks[i] = Double(blocks[from..<to].max() ?? 0)
      }
    }
    let top = partMs > 0 ? 1 : (peaks.max() ?? 0)
    let reply: [String: Any] = [
      "durationMs": total * 1000 / rate,
      "peaks": peaks.map { top > 0 ? $0 / top : 0 },
    ]
    return reply
  }

  // MARK: - Encodage

  private static func pcmBuffer(_ args: [String: Any], rate: Double) throws -> AVAudioPCMBuffer {
    guard let typed = args["samples"] as? FlutterStandardTypedData else {
      throw SoundError(message: "missing_samples")
    }
    let count = typed.data.count / MemoryLayout<Float>.size
    guard count > 0,
      let format = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false),
      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
      let channel = buffer.floatChannelData?[0]
    else { throw SoundError(message: "empty_audio") }
    buffer.frameLength = AVAudioFrameCount(count)
    let target = UnsafeMutableRawBufferPointer(
      start: channel, count: count * MemoryLayout<Float>.size)
    typed.data.copyBytes(to: target)
    return buffer
  }

  /// Paquets Opus bruts (48 kHz mono, trames de 20 ms) et pré-saut de l'encodeur.
  private static func encodeOpus(_ args: [String: Any]) throws -> Any? {
    let input = try pcmBuffer(args, rate: 48000)
    var desc = AudioStreamBasicDescription(
      mSampleRate: 48000, mFormatID: kAudioFormatOpus, mFormatFlags: 0, mBytesPerPacket: 0,
      mFramesPerPacket: 960, mBytesPerFrame: 0, mChannelsPerFrame: 1, mBitsPerChannel: 0,
      mReserved: 0)
    guard let format = AVAudioFormat(streamDescription: &desc),
      let converter = AVAudioConverter(from: input.format, to: format)
    else { throw SoundError(message: "opus_unavailable") }
    let bitRate = 32000
    if converter.applicableEncodeBitRates?.contains(where: { $0.intValue == bitRate }) == true {
      converter.bitRate = bitRate
    }

    var packets: [FlutterStandardTypedData] = []
    let source = Source()
    var finished = false
    while !finished {
      let out = AVAudioCompressedBuffer(
        format: format, packetCapacity: 64,
        maximumPacketSize: max(1500, converter.maximumOutputPacketSize))
      var failure: NSError?
      let status = converter.convert(to: out, error: &failure) { _, inputStatus in
        if source.fed {
          inputStatus.pointee = .endOfStream
          return nil
        }
        source.fed = true
        inputStatus.pointee = .haveData
        return input
      }
      if status == .error {
        if let failure = failure { throw failure }
        throw SoundError(message: "opus_failed")
      }
      if out.packetCount > 0, let table = out.packetDescriptions {
        for i in 0..<Int(out.packetCount) {
          let p = table[i]
          let bytes = Data(
            bytes: out.data.advanced(by: Int(p.mStartOffset)), count: Int(p.mDataByteSize))
          packets.append(FlutterStandardTypedData(bytes: bytes))
        }
      }
      finished = status == .endOfStream || out.packetCount == 0
    }
    guard !packets.isEmpty else { throw SoundError(message: "opus_empty") }
    let reply: [String: Any] = [
      "packets": packets,
      "preSkip": Int(converter.primeInfo.leadingFrames),
    ]
    return reply
  }

  /// Écrit [samples] en AAC dans [output] (.m4a).
  private static func encodeAac(_ args: [String: Any]) throws -> Any? {
    guard let path = args["output"] as? String else { throw SoundError(message: "missing_path") }
    let rate = (args["rate"] as? NSNumber)?.doubleValue ?? 44100
    let input = try pcmBuffer(args, rate: rate)
    let settings: [String: Any] = [
      AVFormatIDKey: kAudioFormatMPEG4AAC,
      AVSampleRateKey: rate,
      AVNumberOfChannelsKey: 1,
      AVEncoderBitRateKey: 96000,
    ]
    // Le fichier n'est complet qu'une fois l'objet libéré.
    try autoreleasepool {
      let file = try AVAudioFile(
        forWriting: URL(fileURLWithPath: path), settings: settings,
        commonFormat: .pcmFormatFloat32, interleaved: false)
      try file.write(from: input)
    }
    return true
  }
}
