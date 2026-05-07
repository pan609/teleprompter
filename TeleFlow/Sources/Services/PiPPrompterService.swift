import UIKit
import AVKit
import Observation
import SwiftUI

// MARK: - UIViewRepresentable

struct PiPLayerHost: UIViewRepresentable {
    let service: PiPPrompterService

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .clear
        container.clipsToBounds = true

        let layer = service.bufferLayer
        layer.videoGravity = .resizeAspect
        container.layer.addSublayer(layer)

        service.log("makeUIView: layer added as sublayer")
        DispatchQueue.main.async {
            let inWindow = container.window != nil
            service.log("makeUIView async: inWindow=\(inWindow), bounds=\(container.bounds)")
            service.onLayerMounted()
        }
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        service.bufferLayer.frame = uiView.bounds
    }
}

// MARK: - PiP Service

@Observable
final class PiPPrompterService: NSObject {

    private(set) var isPiPActive = false
    private(set) var isPiPReady = false
    private(set) var errorMessage: String?
    private(set) var debugLog: String = ""

    let bufferLayer = AVSampleBufferDisplayLayer()

    private var pipController: AVPictureInPictureController?
    private var renderTimer: Timer?
    private var pipPossibleObservation: NSKeyValueObservation?
    private var isConfigured = false
    private var isLayerMounted = false

    private var scriptContent = ""
    private var scrollOffset: CGFloat = 0
    private var totalContentHeight: CGFloat = 0
    private var scrollSpeed: CGFloat = 60
    private var isScrolling = false
    private var fontSize: CGFloat = 20
    private var renderSize = CGSize(width: 400, height: 200)
    private var lastTickTime: CFTimeInterval = 0

    override init() {
        super.init()
        log("init: PiP supported=\(AVPictureInPictureController.isPictureInPictureSupported())")
    }

    deinit { stop() }

    func log(_ msg: String) {
        let line = "[PiP] \(msg)"
        print(line)
        DispatchQueue.main.async {
            self.debugLog += line + "\n"
        }
    }

    // MARK: - Public

    func configure(script: String, speed: CGFloat, fontSize: CGFloat) {
        log("configure: len=\(script.count), speed=\(speed), fontSize=\(fontSize)")

        scriptContent = script
        scrollSpeed = speed
        self.fontSize = fontSize
        scrollOffset = 0
        errorMessage = nil
        totalContentHeight = measureTextHeight()
        isConfigured = true

        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            log("configure: NOT supported!")
            errorMessage = "此设备不支持画中画"
            return
        }

        // Check background modes in Info.plist
        if let modes = Bundle.main.infoDictionary?["UIBackgroundModes"] as? [String] {
            log("configure: bgModes=\(modes)")
        } else if let modes = Bundle.main.infoDictionary?["UIBackgroundModes"] {
            log("configure: bgModes(non-array)=\(type(of: modes)) \(modes)")
        } else {
            log("configure: ⚠️ NO UIBackgroundModes!")
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback)
            try session.setActive(true)
            log("configure: audio OK")
        } catch {
            log("configure: audio FAIL: \(error)")
            errorMessage = "音频设置失败"
        }

        // Check scene state
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
            log("configure: scene.activationState=\(scene.activationState.rawValue) (0=unattached,1=bg,2=inactive,3=active)")
        }
    }

    func onLayerMounted() {
        isLayerMounted = true
        log("onLayerMounted: superlayer=\(bufferLayer.superlayer != nil), frame=\(bufferLayer.frame)")

        if bufferLayer.frame.isEmpty {
            bufferLayer.frame = CGRect(origin: .zero, size: renderSize)
            log("onLayerMounted: fixed frame -> \(renderSize)")
        }

        let _ = renderFrame()
        log("onLayerMounted: rendered, status=\(bufferLayer.status.rawValue)")
    }

    /// Called when user taps Start - creates controller lazily (like UIPiPView)
    func startPiP() {
        log("startPiP: mounted=\(isLayerMounted), configured=\(isConfigured)")

        if bufferLayer.frame.isEmpty {
            bufferLayer.frame = CGRect(origin: .zero, size: renderSize)
        }
        let _ = renderFrame()

        if pipController == nil {
            log("startPiP: creating controller lazily")
            let source = AVPictureInPictureController.ContentSource(
                sampleBufferDisplayLayer: bufferLayer,
                playbackDelegate: self
            )
            let ctrl = AVPictureInPictureController(contentSource: source)
            ctrl.delegate = self
            pipController = ctrl
            log("startPiP: created, isPossible=\(ctrl.isPictureInPicturePossible)")
        }

        guard let ctrl = pipController else { return }

        log("startPiP: isPossible=\(ctrl.isPictureInPicturePossible)")

        if ctrl.isPictureInPicturePossible {
            isScrolling = true
            startRenderLoop()
            DispatchQueue.main.async {
                self.log("startPiP: calling startPictureInPicture()")
                ctrl.startPictureInPicture()
            }
        } else {
            errorMessage = "等待画中画就绪..."
            log("startPiP: observing isPossible...")
            pipPossibleObservation?.invalidate()
            pipPossibleObservation = ctrl.observe(
                \.isPictureInPicturePossible, options: [.initial, .new]
            ) { [weak self] c, change in
                guard let self else { return }
                let val = c.isPictureInPicturePossible
                self.log("KVO isPossible: \(val)")
                if val {
                    self.pipPossibleObservation = nil
                    self.isPiPReady = true
                    self.isScrolling = true
                    self.startRenderLoop()
                    DispatchQueue.main.async {
                        self.errorMessage = nil
                        self.log("KVO: starting PiP now!")
                        c.startPictureInPicture()
                    }
                }
            }
        }
    }

    func stopPiP() {
        pipController?.stopPictureInPicture()
        isScrolling = false
        stopRenderLoop()
    }

    func stop() {
        stopPiP()
        pipPossibleObservation?.invalidate()
        pipPossibleObservation = nil
        pipController = nil
        isConfigured = false
        isLayerMounted = false
    }

    func setSpeed(_ speed: CGFloat) {
        scrollSpeed = speed
    }

    // MARK: - Render

    private func startRenderLoop() {
        stopRenderLoop()
        lastTickTime = 0
        renderTimer = Timer.scheduledTimer(
            withTimeInterval: 1.0 / 30, repeats: true
        ) { [weak self] _ in self?.tick() }
        if let t = renderTimer {
            RunLoop.main.add(t, forMode: .common)
        }
    }

    private func stopRenderLoop() {
        renderTimer?.invalidate()
        renderTimer = nil
    }

    private func tick() {
        let now = CACurrentMediaTime()
        if lastTickTime > 0 && isScrolling {
            let dt = now - lastTickTime
            scrollOffset += scrollSpeed * CGFloat(dt) * 0.5
            let maxOff = max(0, totalContentHeight - renderSize.height)
            if scrollOffset >= maxOff {
                scrollOffset = maxOff
                isScrolling = false
            }
        }
        lastTickTime = now
        let _ = renderFrame()
    }

    @discardableResult
    private func renderFrame() -> Bool {
        if bufferLayer.status == .failed {
            bufferLayer.flush()
        }
        guard let buf = makeSampleBuffer() else { return false }
        bufferLayer.enqueue(buf)
        return true
    }

    // MARK: - Sample Buffer

    private func makeSampleBuffer() -> CMSampleBuffer? {
        let scale: CGFloat = UIScreen.main.scale
        let w = Int(renderSize.width * scale)
        let h = Int(renderSize.height * scale)

        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault, w, h,
            kCVPixelFormatType_32ARGB,
            [
                kCVPixelBufferCGImageCompatibilityKey: kCFBooleanTrue!,
                kCVPixelBufferCGBitmapContextCompatibilityKey: kCFBooleanTrue!,
                kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
            ] as CFDictionary,
            &pixelBuffer
        )
        guard status == kCVReturnSuccess, let pb = pixelBuffer else { return nil }

        CVPixelBufferLockBaseAddress(pb, [])
        defer { CVPixelBufferUnlockBaseAddress(pb, []) }

        guard let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(pb),
            width: w, height: h,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        ) else { return nil }

        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: scale, y: -scale)
        drawContent(in: ctx, size: renderSize)

        var formatDesc: CMFormatDescription?
        let fmtStatus = CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pb,
            formatDescriptionOut: &formatDesc
        )
        guard fmtStatus == noErr, let fmt = formatDesc else { return nil }

        let now = CMTime(seconds: CACurrentMediaTime(), preferredTimescale: 60)
        let timing = CMSampleTimingInfo(
            duration: CMTime(seconds: 1, preferredTimescale: 60),
            presentationTimeStamp: now,
            decodeTimeStamp: now
        )
        return try? CMSampleBuffer(
            imageBuffer: pb,
            formatDescription: fmt,
            sampleTiming: timing
        )
    }

    private func drawContent(in ctx: CGContext, size: CGSize) {
        UIGraphicsPushContext(ctx)

        UIColor(white: 0, alpha: 0.3).setFill()
        UIRectFill(CGRect(origin: .zero, size: size))

        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.lineSpacing = 6

        let shadow = NSShadow()
        shadow.shadowColor = UIColor.black.withAlphaComponent(0.9)
        shadow.shadowBlurRadius = 4
        shadow.shadowOffset = CGSize(width: 0, height: 1)

        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: fontSize, weight: .bold),
            .foregroundColor: UIColor.white,
            .paragraphStyle: para,
            .shadow: shadow,
        ]

        let rect = CGRect(
            x: 12, y: -scrollOffset,
            width: size.width - 24,
            height: totalContentHeight + size.height
        )
        (scriptContent as NSString).draw(in: rect, withAttributes: attrs)

        UIGraphicsPopContext()
    }

    private func measureTextHeight() -> CGFloat {
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.lineSpacing = 6
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: fontSize, weight: .bold),
            .paragraphStyle: para,
        ]
        let r = (scriptContent as NSString).boundingRect(
            with: CGSize(width: renderSize.width - 24, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attrs, context: nil
        )
        return ceil(r.height)
    }
}

// MARK: - AVPictureInPictureControllerDelegate

extension PiPPrompterService: AVPictureInPictureControllerDelegate {
    func pictureInPictureControllerWillStartPictureInPicture(_ c: AVPictureInPictureController) {
        log("delegate: willStart")
        isPiPActive = true
    }

    func pictureInPictureControllerWillStopPictureInPicture(_ c: AVPictureInPictureController) {
        log("delegate: willStop")
        renderTimer?.invalidate()
        renderTimer = nil
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ c: AVPictureInPictureController) {
        log("delegate: didStop")
        isPiPActive = false
        isScrolling = false
    }

    func pictureInPictureController(_ c: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        log("delegate: FAILED: \(error)")
        errorMessage = "启动失败: \(error.localizedDescription)"
        isPiPActive = false
    }
}

// MARK: - AVPictureInPictureSampleBufferPlaybackDelegate

extension PiPPrompterService: AVPictureInPictureSampleBufferPlaybackDelegate {
    func pictureInPictureController(_ c: AVPictureInPictureController, setPlaying playing: Bool) {
        isScrolling = playing
        if playing { lastTickTime = 0; startRenderLoop() }
        else { stopRenderLoop() }
    }

    func pictureInPictureControllerTimeRangeForPlayback(_ c: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .zero, duration: CMTime(value: 3600 * 24, timescale: 1))
    }

    func pictureInPictureControllerIsPlaybackPaused(_ c: AVPictureInPictureController) -> Bool {
        !isScrolling
    }

    func pictureInPictureController(_ c: AVPictureInPictureController,
                                    didTransitionToRenderSize s: CMVideoDimensions) {
        renderSize = CGSize(width: CGFloat(s.width), height: CGFloat(s.height))
        totalContentHeight = measureTextHeight()
    }

    func pictureInPictureController(_ c: AVPictureInPictureController,
                                    skipByInterval skipInterval: CMTime,
                                    completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}
