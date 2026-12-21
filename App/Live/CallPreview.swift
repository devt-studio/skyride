import AVKit
import SwiftUI

/// The call preview uses an independent rendering path. Never pass its output
/// to the sender. The image and marker belong to the same accepted frame.
@MainActor final class CallPreview: NSObject, @preconcurrency AVPictureInPictureControllerDelegate {
    weak var anchor: UIView?
    private var pip: AVPictureInPictureController?
    private var layer: AVSampleBufferDisplayLayer?
    private var pinUntil = ContinuousClock.now
    private var didOpen = false
    var closed: () -> Void = {}
    static var supported: Bool { AVPictureInPictureController.isPictureInPictureSupported() }
    var enabled: Bool { pip != nil }

    func start() async -> Bool {
        guard Self.supported, let anchor, anchor.window != nil, pip == nil else { return false }
        let content = AVPictureInPictureVideoCallViewController()
        content.preferredContentSize = CGSize(width: 360, height: 640)
        let display = AVSampleBufferDisplayLayer()
        display.videoGravity = .resizeAspect
        display.backgroundColor = UIColor.black.cgColor
        let host = VideoHost(layer: display)
        host.frame = content.view.bounds
        host.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        content.view.addSubview(host)
        layer = display
        let source = AVPictureInPictureController.ContentSource(activeVideoCallSourceView: anchor,
                                                               contentViewController: content)
        let controller = AVPictureInPictureController(contentSource: source)
        pip = controller
        controller.delegate = self
        for _ in 0..<20 where !controller.isPictureInPicturePossible {
            guard !Task.isCancelled, pip === controller else { return false }
            try? await Task.sleep(for: .milliseconds(40))
        }
        guard pip === controller else { return false }
        guard !Task.isCancelled, controller.isPictureInPicturePossible else {
            stop()
            return false
        }
        controller.startPictureInPicture()
        for _ in 0..<35 where !didOpen && pip === controller && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(40))
        }
        guard pip === controller else { return false }
        guard didOpen else { stop(); return false }
        return true
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        if pip === controller { didOpen = true }
    }
    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        if pip === controller { stop() }
    }
    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        guard pip === controller else { return }
        let end = didOpen
        stop()
        if end { closed() }
    }
    func clear() {
        layer?.flushAndRemoveImage()
        pinUntil = .now
    }
    func stop() {
        clear()
        didOpen = false
        pip?.delegate = nil
        pip?.stopPictureInPicture()
        pip?.contentSource = nil
        pip = nil
        layer = nil
    }

    func draw(_ jpeg: Data, mark: CursorMark? = nil) {
        guard let layer, didOpen, mark != nil || ContinuousClock.now >= pinUntil,
              let buffer = Self.render(jpeg, mark: mark) else { return }
        if let mark {
            pinUntil = ContinuousClock.now.advanced(by: .milliseconds(mark.kind == .aim ? 350 : 700))
        }
        if layer.status == .failed { layer.flush() }
        layer.sampleBufferRenderer.enqueue(buffer)
    }

    static func render(_ jpeg: Data, mark: CursorMark?) -> CMSampleBuffer? {
        guard let image = UIImage(data: jpeg)?.cgImage, image.width > 0 && image.height > 0 else { return nil }
        let scale = min(360 / Double(image.width), 640 / Double(image.height))
        let w = max(2, Int(Double(image.width) * scale) & ~1)
        let h = max(2, Int(Double(image.height) * scale) & ~1)
        let options = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary
        var pixel: CVPixelBuffer?
        guard CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_32BGRA, options, &pixel) == kCVReturnSuccess,
              let pixel, CVPixelBufferLockBaseAddress(pixel, []) == kCVReturnSuccess else { return nil }
        do {
            defer { CVPixelBufferUnlockBaseAddress(pixel, []) }
            guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pixel), width: w, height: h,
                                      bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pixel),
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue |
                                          CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            if let mark {
                ctx.translateBy(x: mark.x * Double(w), y: (1 - mark.y) * Double(h))
                ctx.setLineJoin(.round)
                let dark = UIColor(red: 0.01, green: 0.12, blue: 0.17, alpha: 1).cgColor
                let bright = UIColor(red: 0.76, green: 1, blue: 0.22, alpha: 1).cgColor
                if mark.kind == .aim {
                    ctx.scaleBy(x: mark.x > 0.78 ? -1 : 1, y: mark.y > 0.83 ? -1 : 1)
                    ctx.move(to: .zero)
                    for p in [CGPoint(x: 15, y: -57), CGPoint(x: 28, y: -31), CGPoint(x: 56, y: -23)] {
                        ctx.addLine(to: p)
                    }
                    ctx.closePath()
                    ctx.setLineWidth(6)
                    ctx.setStrokeColor(dark)
                    ctx.setFillColor(bright)
                    ctx.drawPath(using: .fillStroke)
                } else {
                    if mark.kind == .estimated { ctx.setLineDash(phase: 0, lengths: [10,6]) }
                    for (line, color) in [(13.0, dark), (6.0, bright)] {
                        ctx.setLineWidth(line)
                        ctx.setStrokeColor(color)
                        ctx.strokeEllipse(in: CGRect(x: -31, y: -31, width: 62, height: 62))
                    }
                    ctx.setFillColor(dark)
                    ctx.fillEllipse(in: CGRect(x: -11, y: -11, width: 22, height: 22))
                    ctx.setFillColor(bright)
                    ctx.fillEllipse(in: CGRect(x: -7, y: -7, width: 14, height: 14))
                }
            }
        }
        var info: CMVideoFormatDescription?
        guard CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: pixel,
                                                            formatDescriptionOut: &info) == noErr,
              let info else { return nil }
        var timing = CMSampleTimingInfo(duration: .invalid,
            presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()), decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        guard CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: pixel, formatDescription: info,
                    sampleTiming: &timing, sampleBufferOut: &sample) == noErr, let sample else { return nil }
        let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) as? [NSMutableDictionary]
        attachments?.first?[kCMSampleAttachmentKey_DisplayImmediately] = true
        return sample
    }
}

private final class VideoHost: UIView {
    let display: AVSampleBufferDisplayLayer
    init(layer: AVSampleBufferDisplayLayer) {
        display = layer
        super.init(frame: .zero)
        self.layer.addSublayer(display)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        display.frame = bounds
    }
}

struct CallAnchor: UIViewRepresentable {
    let preview: CallPreview
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        preview.anchor = view
        return view
    }
    func updateUIView(_ uiView: UIView, context: Context) {}
}
