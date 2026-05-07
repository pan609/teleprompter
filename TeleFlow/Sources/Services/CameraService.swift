import AVFoundation
import UIKit
import SwiftUI
import Observation

@Observable
final class CameraService: NSObject {
    enum RecordingState {
        case idle
        case recording(startTime: Date)
    }

    private(set) var recordingState: RecordingState = .idle
    private(set) var isUsingFrontCamera = true
    private(set) var recordedVideoURL: URL?
    private(set) var error: String?
    private(set) var recordingDuration: TimeInterval = 0
    private(set) var currentZoomFactor: CGFloat = 1.0
    private(set) var minZoomFactor: CGFloat = 1.0
    private(set) var maxZoomFactor: CGFloat = 5.0

    let session = AVCaptureSession()
    private var videoInput: AVCaptureDeviceInput?
    private var audioInput: AVCaptureDeviceInput?
    private let movieOutput = AVCaptureMovieFileOutput()
    private var durationTimer: Timer?
    private var lastPinchScale: CGFloat = 1.0

    var isRecording: Bool {
        if case .recording = recordingState { return true }
        return false
    }

    var currentDevice: AVCaptureDevice? {
        videoInput?.device
    }

    func configure() {
        session.beginConfiguration()
        session.sessionPreset = .high

        if let camera = camera(for: .front),
           let input = try? AVCaptureDeviceInput(device: camera),
           session.canAddInput(input) {
            session.addInput(input)
            videoInput = input
            updateZoomLimits(for: camera)
        }

        if let mic = AVCaptureDevice.default(for: .audio),
           let input = try? AVCaptureDeviceInput(device: mic),
           session.canAddInput(input) {
            session.addInput(input)
            audioInput = input
        }

        if session.canAddOutput(movieOutput) {
            session.addOutput(movieOutput)
        }

        session.commitConfiguration()
    }

    func start() {
        guard !session.isRunning else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.session.startRunning()
        }
    }

    func stop() {
        guard session.isRunning else { return }
        session.stopRunning()
    }

    // MARK: - Camera Switch

    func switchCamera() {
        session.beginConfiguration()

        if let current = videoInput {
            session.removeInput(current)
        }

        isUsingFrontCamera.toggle()
        let position: AVCaptureDevice.Position = isUsingFrontCamera ? .front : .back

        if let camera = camera(for: position),
           let input = try? AVCaptureDeviceInput(device: camera),
           session.canAddInput(input) {
            session.addInput(input)
            videoInput = input
            currentZoomFactor = 1.0
            updateZoomLimits(for: camera)
        }

        session.commitConfiguration()
    }

    // MARK: - Zoom

    func setZoom(_ factor: CGFloat) {
        guard let device = currentDevice else { return }
        let clamped = max(minZoomFactor, min(factor, maxZoomFactor))

        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = clamped
            device.unlockForConfiguration()
            currentZoomFactor = clamped
        } catch {}
    }

    func handlePinchEnded() {
        lastPinchScale = currentZoomFactor
    }

    func handlePinchChanged(scale: CGFloat) {
        setZoom(lastPinchScale * scale)
    }

    // MARK: - Focus

    /// pointInView 是相对于预览视图的归一化坐标 (0-1)
    func focus(at pointInView: CGPoint) {
        guard let device = currentDevice, !isUsingFrontCamera else { return }

        do {
            try device.lockForConfiguration()

            if device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = pointInView
                device.focusMode = .autoFocus
            }

            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = pointInView
                device.exposureMode = .autoExpose
            }

            device.unlockForConfiguration()
        } catch {}
    }

    // MARK: - Recording

    func startRecording() {
        guard !movieOutput.isRecording else { return }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("TeleFlow_\(Int(Date().timeIntervalSince1970))")
            .appendingPathExtension("mov")

        movieOutput.startRecording(to: url, recordingDelegate: self)
        recordingState = .recording(startTime: Date())
        recordingDuration = 0

        durationTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self, case .recording(let start) = self.recordingState else { return }
            self.recordingDuration = Date().timeIntervalSince(start)
        }
    }

    func stopRecording() {
        guard movieOutput.isRecording else { return }
        movieOutput.stopRecording()
        durationTimer?.invalidate()
        durationTimer = nil
    }

    // MARK: - Private

    private func camera(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        // 优先选择包含超广角的虚拟设备，以支持 <1.0x 变焦
        let discoverySession = AVCaptureDevice.DiscoverySession(
            deviceTypes: [
                .builtInTripleCamera,
                .builtInDualWideCamera,
                .builtInDualCamera,
                .builtInWideAngleCamera,
            ],
            mediaType: .video,
            position: position
        )
        return discoverySession.devices.first
    }

    private func updateZoomLimits(for device: AVCaptureDevice) {
        minZoomFactor = device.minAvailableVideoZoomFactor
        maxZoomFactor = min(device.maxAvailableVideoZoomFactor, 10.0)
        currentZoomFactor = max(minZoomFactor, min(currentZoomFactor, maxZoomFactor))
    }
}

extension CameraService: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: (any Error)?
    ) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let error {
                self.error = error.localizedDescription
            } else {
                self.recordedVideoURL = outputFileURL
            }
            self.recordingState = .idle
        }
    }
}

// MARK: - Camera Preview (UIViewRepresentable)

struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession
    var onTapToFocus: ((CGPoint) -> Void)?

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        view.onTapToFocus = onTapToFocus
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {
        uiView.onTapToFocus = onTapToFocus
    }

    class PreviewUIView: UIView {
        var onTapToFocus: ((CGPoint) -> Void)?

        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let touch = touches.first else { return }
            let location = touch.location(in: self)
            let devicePoint = previewLayer.captureDevicePointConverted(fromLayerPoint: location)
            onTapToFocus?(devicePoint)
        }
    }
}
