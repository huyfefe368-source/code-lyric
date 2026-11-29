import AVFoundation
import Flutter
import UIKit

/// Encoder native cho iOS: nhận frame raw RGBA từ Dart, ghi video H.264
/// bằng AVAssetWriter rồi ghép nhạc gốc bằng AVAssetExportSession.
/// Gửi raw thay vì PNG để bỏ chi phí nén/giải nén từng frame.
final class VideoExporter {
  private var writer: AVAssetWriter?
  private var input: AVAssetWriterInput?
  private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
  private var tempVideoURL: URL?
  private var audioPath: String = ""
  private var outputPath: String = ""
  private var width: Int = 720
  private var height: Int = 1280
  private var fps: Int32 = 30
  private var bitrate: Int = 6_000_000
  private var frameCount: Int64 = 0

  static func register(with messenger: FlutterBinaryMessenger) {
    let exporter = VideoExporter()
    let channel = FlutterMethodChannel(
      name: "com.vortex.code_lyrics/export",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "startExport":
        guard let args = call.arguments as? [String: Any],
              let w = args["width"] as? Int,
              let h = args["height"] as? Int,
              let f = args["fps"] as? Int,
              let audio = args["audioPath"] as? String,
              let output = args["outputPath"] as? String
        else {
          result(FlutterError(code: "BAD_ARGS", message: "Thiếu tham số export", details: nil))
          return
        }
        let bitrate = args["bitrate"] as? Int ?? 6_000_000
        do {
          try exporter.start(width: w, height: h, fps: Int32(f), bitrate: bitrate, audioPath: audio, outputPath: output)
          result(true)
        } catch {
          result(FlutterError(code: "START_FAILED", message: "\(error)", details: nil))
        }
      case "sendFrame":
        guard let args = call.arguments as? [String: Any],
              let data = args["rgba"] as? FlutterStandardTypedData
        else {
          result(FlutterError(code: "BAD_ARGS", message: "Thiếu frame RGBA", details: nil))
          return
        }
        do {
          try exporter.appendFrame(rgbaData: data.data)
          result(true)
        } catch {
          result(FlutterError(code: "FRAME_FAILED", message: "\(error)", details: nil))
        }
      case "finishExport":
        exporter.finish { outcome in
          switch outcome {
          case .success(let path):
            result(path)
          case .failure(let error):
            result(FlutterError(code: "FINISH_FAILED", message: "\(error)", details: nil))
          }
        }
      case "cancelExport":
        exporter.cancel()
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func start(width: Int, height: Int, fps: Int32, bitrate: Int, audioPath: String, outputPath: String) throws {
    self.width = width
    self.height = height
    self.fps = fps
    self.bitrate = bitrate
    self.audioPath = audioPath
    self.outputPath = outputPath
    self.frameCount = 0

    let temp = FileManager.default.temporaryDirectory
      .appendingPathComponent("code_lyrics_video_\(UUID().uuidString).mp4")
    tempVideoURL = temp
    let writer = try AVAssetWriter(outputURL: temp, fileType: .mp4)
    let settings: [String: Any] = [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: width,
      AVVideoHeightKey: height,
      AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: bitrate,
        AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
      ],
    ]
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
    input.expectsMediaDataInRealTime = false
    let attrs: [String: Any] = [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey as String: width,
      kCVPixelBufferHeightKey as String: height,
    ]
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: attrs
    )
    writer.add(input)
    self.writer = writer
    self.input = input
    self.adaptor = adaptor
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)
  }

  private func appendFrame(rgbaData: Data) throws {
    guard let input = input, let adaptor = adaptor else {
      throw NSError(domain: "VideoExporter", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Chưa startExport"])
    }
    guard rgbaData.count >= width * height * 4 else {
      throw NSError(domain: "VideoExporter", code: 2,
                    userInfo: [NSLocalizedDescriptionKey: "Frame RGBA thiếu dữ liệu"])
    }
    var buffer: CVPixelBuffer?
    let status = CVPixelBufferCreate(
      kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, nil, &buffer
    )
    guard status == kCVReturnSuccess, let pixelBuffer = buffer else {
      throw NSError(domain: "VideoExporter", code: 3,
                    userInfo: [NSLocalizedDescriptionKey: "Không tạo được pixel buffer"])
    }
    CVPixelBufferLockBaseAddress(pixelBuffer, [])
    if let base = CVPixelBufferGetBaseAddress(pixelBuffer) {
      let dst = base.assumingMemoryBound(to: UInt8.self)
      let dstStride = CVPixelBufferGetBytesPerRow(pixelBuffer)
      rgbaData.withUnsafeBytes { raw in
        guard let src = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
        // RGBA -> BGRA: hoán đổi kênh R và B từng pixel.
        for y in 0..<height {
          var s = y * width * 4
          var d = y * dstStride
          for _ in 0..<width {
            dst[d] = src[s + 2]
            dst[d + 1] = src[s + 1]
            dst[d + 2] = src[s]
            dst[d + 3] = src[s + 3]
            s += 4
            d += 4
          }
        }
      }
    }
    CVPixelBufferUnlockBaseAddress(pixelBuffer, [])

    while !input.isReadyForMoreMediaData {
      Thread.sleep(forTimeInterval: 0.005)
    }
    let time = CMTime(value: frameCount, timescale: fps)
    adaptor.append(pixelBuffer, withPresentationTime: time)
    frameCount += 1
  }

  private func finish(completion: @escaping (Result<String, Error>) -> Void) {
    guard let writer = writer, let input = input, let tempVideoURL = tempVideoURL else {
      completion(.failure(NSError(domain: "VideoExporter", code: 4,
                                   userInfo: [NSLocalizedDescriptionKey: "Chưa startExport"])))
      return
    }
    input.markAsFinished()
    writer.finishWriting { [weak self] in
      guard let self = self else { return }
      if writer.status != .completed {
        completion(.failure(writer.error ?? NSError(domain: "VideoExporter", code: 5,
                                                     userInfo: [NSLocalizedDescriptionKey: "Ghi video thất bại"])))
        return
      }
      self.muxAudio(videoURL: tempVideoURL, completion: completion)
    }
  }

  private func muxAudio(videoURL: URL, completion: @escaping (Result<String, Error>) -> Void) {
    let videoAsset = AVURLAsset(url: videoURL)
    let audioAsset = AVURLAsset(url: URL(fileURLWithPath: audioPath))
    let composition = AVMutableComposition()
    do {
      guard let videoTrack = videoAsset.tracks(withMediaType: .video).first,
            let compVideo = composition.addMutableTrack(
              withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
      else {
        throw NSError(domain: "VideoExporter", code: 6,
                      userInfo: [NSLocalizedDescriptionKey: "Không có track video"])
      }
      let duration = videoAsset.duration
      try compVideo.insertTimeRange(
        CMTimeRange(start: .zero, duration: duration), of: videoTrack, at: .zero)
      if let audioTrack = audioAsset.tracks(withMediaType: .audio).first,
         let compAudio = composition.addMutableTrack(
           withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
        let audioDur = CMTimeMinimum(duration, audioAsset.duration)
        try compAudio.insertTimeRange(
          CMTimeRange(start: .zero, duration: audioDur), of: audioTrack, at: .zero)
      }
    } catch {
      completion(.failure(error))
      return
    }
    let outURL = URL(fileURLWithPath: outputPath)
    try? FileManager.default.removeItem(at: outURL)
    guard let session = AVAssetExportSession(
      asset: composition, presetName: AVAssetExportPresetHighestQuality)
    else {
      completion(.failure(NSError(domain: "VideoExporter", code: 7,
                                   userInfo: [NSLocalizedDescriptionKey: "Không tạo được export session"])))
      return
    }
    session.outputURL = outURL
    session.outputFileType = .mp4
    session.shouldOptimizeForNetworkUse = true
    session.exportAsynchronously {
      try? FileManager.default.removeItem(at: videoURL)
      if session.status == .completed {
        completion(.success(self.outputPath))
      } else {
        completion(.failure(session.error ?? NSError(domain: "VideoExporter", code: 8,
                                                      userInfo: [NSLocalizedDescriptionKey: "Ghép nhạc thất bại"])))
      }
    }
  }

  private func cancel() {
    writer?.cancelWriting()
    if let temp = tempVideoURL {
      try? FileManager.default.removeItem(at: temp)
    }
    writer = nil
    input = nil
    adaptor = nil
  }
}
