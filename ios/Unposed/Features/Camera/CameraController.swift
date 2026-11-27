@preconcurrency import AVFoundation
import UIKit

/// Yalnızca uygulama içi kamera. Galeriye erişim yok (Photos çerçevesi hiç bağlanmaz).
final class CameraController: NSObject, @unchecked Sendable, AVCapturePhotoCaptureDelegate {
  let session = AVCaptureSession()
  private let output = AVCapturePhotoOutput()
  private let queue = DispatchQueue(label: "unposed.camera")
  private var input: AVCaptureDeviceInput?
  private var continuation: CheckedContinuation<UIImage, Error>?
  private(set) var position: AVCaptureDevice.Position = .front

  static var hasCamera: Bool {
    AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .unspecified) != nil
  }

  static func requestAccess() async -> Bool {
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized: return true
    case .notDetermined: return await AVCaptureDevice.requestAccess(for: .video)
    default: return false
    }
  }

  func start() {
    queue.async { [self] in
      guard input == nil else { if !session.isRunning { session.startRunning() }; return }
      session.beginConfiguration()
      session.sessionPreset = .photo
      configure(position)
      if session.canAddOutput(output) { session.addOutput(output) }
      output.maxPhotoQualityPrioritization = .balanced
      session.commitConfiguration()
      session.startRunning()
    }
  }

  func stop() { queue.async { [self] in if session.isRunning { session.stopRunning() } } }

  func flip() {
    queue.async { [self] in
      position = position == .front ? .back : .front
      session.beginConfiguration()
      configure(position)
      session.commitConfiguration()
    }
  }

  private func configure(_ pos: AVCaptureDevice.Position) {
    if let input { session.removeInput(input) }
    guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: pos),
          let newInput = try? AVCaptureDeviceInput(device: device), session.canAddInput(newInput) else { return }
    session.addInput(newInput)
    input = newInput
  }

  func capture() async throws -> UIImage {
    try await withCheckedThrowingContinuation { c in
      queue.async { [self] in
        continuation = c
        let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
        if let conn = output.connection(with: .video), conn.isVideoMirroringSupported {
          conn.isVideoMirrored = position == .front
        }
        output.capturePhoto(with: settings, delegate: self)
      }
    }
  }

  func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
    if let data = photo.fileDataRepresentation(), let img = UIImage(data: data) {
      continuation?.resume(returning: img)
    } else {
      continuation?.resume(throwing: error ?? CocoaError(.fileReadCorruptFile))
    }
    continuation = nil
  }
}
