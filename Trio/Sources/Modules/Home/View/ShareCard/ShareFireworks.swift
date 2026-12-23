import AVFoundation
import SwiftUI

/// Fireworks behind the New Year's Eve share card, in the glucose bobble's colors.
///
/// Every frame is a pure function of `time`, so the preview and the video match, and the last frame runs
/// into the first without a jump. The still image shows a hand-picked set of open bursts instead.
enum ShareFireworks {
    /// Length of one seamless loop, in seconds.
    static let loopDuration: Double = 6
    /// Bursts of the still image: index into `shells` and how far each has opened.
    private static let stillBursts: [(shell: Int, progress: Double)] = [(0, 0.34), (5, 0.2), (7, 0.4), (6, 0.16), (8, 0.3)]

    private static let riseDuration: Double = 0.7
    private static let burstDuration: Double = 2.3

    private struct Shell {
        /// Launch time within the loop.
        let start: Double
        /// Burst center in unit coordinates of the card.
        let center: CGPoint
        /// Burst radius relative to the card's width.
        let radius: Double
        let color: SIMD3<Double>
        let sparks: Int
    }

    private static let violet = SIMD3(0.72, 0.34, 1.0)
    private static let blue = SIMD3(0.42, 0.55, 1.0)
    private static let cyan = SIMD3(0.26, 0.80, 0.98)
    private static let white = SIMD3(0.92, 0.95, 1.0)

    private static let shells: [Shell] = [
        Shell(start: 0.0, center: CGPoint(x: 0.16, y: 0.17), radius: 0.30, color: cyan, sparks: 64),
        Shell(start: 0.7, center: CGPoint(x: 0.86, y: 0.14), radius: 0.33, color: violet, sparks: 72),
        Shell(start: 1.3, center: CGPoint(x: 0.09, y: 0.38), radius: 0.22, color: blue, sparks: 52),
        Shell(start: 1.55, center: CGPoint(x: 0.91, y: 0.36), radius: 0.23, color: cyan, sparks: 56),
        Shell(start: 2.5, center: CGPoint(x: 0.24, y: 0.09), radius: 0.32, color: violet, sparks: 72),
        Shell(start: 3.1, center: CGPoint(x: 0.91, y: 0.27), radius: 0.25, color: white, sparks: 64),
        Shell(start: 3.8, center: CGPoint(x: 0.13, y: 0.32), radius: 0.30, color: blue, sparks: 64),
        Shell(start: 4.4, center: CGPoint(x: 0.88, y: 0.08), radius: 0.28, color: cyan, sparks: 60),
        Shell(start: 5.0, center: CGPoint(x: 0.50, y: 0.05), radius: 0.36, color: violet, sparks: 72)
    ]

    /// Draws the frame at `time`, or the still image for `nil`, into a context whose origin is the top left.
    static func draw(at time: Double?, in context: CGContext, size: CGSize) {
        context.saveGState()
        defer { context.restoreGState() }
        context.setBlendMode(.plusLighter)
        context.setLineCap(.round)

        guard let time else {
            for burst in stillBursts {
                let seed = UInt64(burst.shell + 1)
                drawBurst(shells[burst.shell], seed: seed, progress: burst.progress, in: context, size: size)
            }
            return
        }

        for (index, shell) in shells.enumerated() {
            var age = (time - shell.start).truncatingRemainder(dividingBy: loopDuration)
            if age < 0 { age += loopDuration }
            if age < riseDuration {
                drawRise(shell, progress: age / riseDuration, in: context, size: size)
            } else if age < riseDuration + burstDuration {
                let progress = (age - riseDuration) / burstDuration
                drawBurst(shell, seed: UInt64(index + 1), progress: progress, in: context, size: size)
            }
        }
    }

    private static func drawRise(_ shell: Shell, progress: Double, in context: CGContext, size: CGSize) {
        func point(_ progress: Double) -> CGPoint {
            let eased = 1 - pow(1 - progress, 2)
            let startY = shell.center.y + 0.45
            return CGPoint(
                x: shell.center.x * size.width,
                y: (startY + (shell.center.y - startY) * eased) * size.height
            )
        }
        let head = point(progress)
        let tail = point(max(0, progress - 0.14))
        stroke(
            from: tail, to: head, color: white,
            alpha: 0.7 * (1 - progress * 0.6) * fade(atY: tail.y / size.height), width: size.width * 0.004, in: context
        )
    }

    private static func drawBurst(
        _ shell: Shell,
        seed: UInt64,
        progress: Double,
        in context: CGContext,
        size: CGSize
    ) {
        var random = SeededGenerator(state: seed &* 0x9E37_79B9_7F4A_7C15)
        let center = CGPoint(x: shell.center.x * size.width, y: shell.center.y * size.height)

        // A brief flash as the shell opens
        if progress < 0.14 {
            let strength = 1 - progress / 0.14
            glow(at: center, radius: size.width * 0.16, color: shell.color, alpha: 0.5 * strength, in: context)
        }

        for spark in 0 ..< shell.sparks {
            let angle = (Double(spark) + Double.random(in: -0.35 ... 0.35, using: &random)) / Double(shell.sparks) * 2 * .pi
            // Weighted to the rim, with some sparks inside, so the burst looks round rather than like a ring
            let reach = shell.radius * size.width * (
                spark % 3 == 0 ? Double.random(in: 0.2 ... 0.75, using: &random)
                    : Double.random(in: 0.82 ... 1.0, using: &random)
            )
            let twinkle = Double.random(in: 0 ... 2 * .pi, using: &random)
            let whiteness = Double.random(in: 0 ... 0.45, using: &random)

            func point(_ progress: Double) -> CGPoint {
                let distance = reach * (1 - pow(1 - progress, 3))
                let drop = size.height * 0.07 * progress * progress
                return CGPoint(x: center.x + cos(angle) * distance, y: center.y + sin(angle) * distance + drop)
            }

            let head = point(progress)
            let flicker = progress > 0.45 ? 0.7 + 0.3 * sin(twinkle + progress * 45) : 1
            let alpha = pow(1 - progress, 0.9) * flicker * fade(atY: head.y / size.height)
            guard alpha > 0.01 else { continue }

            // A tail that thins out and dims behind a bright head
            let color = shell.color + (white - shell.color) * whiteness
            let width = size.width * 0.0042 * (1 - progress * 0.45)
            let steps = 5
            for step in 0 ..< steps {
                let near = Double(step) / Double(steps)
                let far = Double(step + 1) / Double(steps)
                let tail = 0.2 * (1 - progress * 0.3)
                stroke(
                    from: point(max(0, progress - tail * far)), to: point(max(0, progress - tail * near)),
                    color: step == 0 ? color + (white - color) * 0.45 : color,
                    alpha: alpha * pow(1 - near, 1.6), width: width * (1 - near * 0.6), in: context
                )
            }
        }
    }

    /// Full strength around the bobble and gone where the graph starts, so no spark reads as a data point.
    private static func fade(atY y: Double) -> Double {
        1 - min(max((y - 0.38) / 0.11, 0), 1)
    }

    /// A line with a soft halo.
    private static func stroke(
        from start: CGPoint,
        to end: CGPoint,
        color: SIMD3<Double>,
        alpha: Double,
        width: Double,
        in context: CGContext
    ) {
        for (scale, strength) in [(5.0, 0.05), (2.6, 0.12), (1.0, 0.9)] {
            context.setStrokeColor(red: color.x, green: color.y, blue: color.z, alpha: alpha * strength)
            context.setLineWidth(width * scale)
            context.move(to: start)
            context.addLine(to: end)
            context.strokePath()
        }
    }

    private static func glow(at center: CGPoint, radius: Double, color: SIMD3<Double>, alpha: Double, in context: CGContext) {
        let colors = [
            CGColor(srgbRed: color.x, green: color.y, blue: color.z, alpha: alpha),
            CGColor(srgbRed: color.x, green: color.y, blue: color.z, alpha: 0)
        ]
        guard let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: [0, 1]) else { return }
        context.drawRadialGradient(
            gradient,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: radius,
            options: []
        )
    }

    /// Same sparks on every frame and every phone.
    private struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var value = state
            value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
            value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
            return value ^ (value >> 31)
        }
    }
}

/// The fireworks as a view: moving, or the still image's bursts.
struct ShareFireworksView: View {
    var isAnimated = false

    var body: some View {
        if isAnimated {
            TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
                canvas(at: timeline.date.timeIntervalSinceReferenceDate)
            }
        } else {
            canvas(at: nil)
        }
    }

    private func canvas(at time: Double?) -> some View {
        Canvas { context, size in
            context.withCGContext { ShareFireworks.draw(at: time, in: $0, size: size) }
        }
    }
}

/// Writes one loop of the animated card as an H.264 video.
///
/// The card is rendered only once, as a background and a transparent foreground; each frame just draws
/// the fireworks between the two.
enum ShareCardVideo {
    enum VideoError: Error {
        case setupFailed
        case frameFailed
    }

    static let framesPerSecond: Int32 = 30

    static func write(background: CGImage, foreground: CGImage, to url: URL) async throws {
        let width = background.width
        let height = background.height
        try? FileManager.default.removeItem(at: url)

        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ],
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 8_000_000]
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height
        ])
        guard writer.canAdd(input) else { throw VideoError.setupFailed }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? VideoError.setupFailed }
        writer.startSession(atSourceTime: .zero)

        do {
            let frameCount = Int(ShareFireworks.loopDuration * Double(framesPerSecond))
            for frame in 0 ..< frameCount {
                while !input.isReadyForMoreMediaData {
                    guard writer.status == .writing else { throw writer.error ?? VideoError.frameFailed }
                    try await Task.sleep(for: .milliseconds(5))
                }
                try Task.checkCancellation()
                let time = Double(frame) / Double(framesPerSecond)
                guard let pool = adaptor.pixelBufferPool,
                      let buffer = makeFrame(at: time, background: background, foreground: foreground, pool: pool),
                      adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: framesPerSecond))
                else { throw writer.error ?? VideoError.frameFailed }
            }
        } catch {
            writer.cancelWriting()
            throw error
        }

        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? VideoError.frameFailed }
    }

    private static func makeFrame(
        at time: Double,
        background: CGImage,
        foreground: CGImage,
        pool: CVPixelBufferPool
    ) -> CVPixelBuffer? {
        autoreleasepool {
            var created: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &created)
            guard let buffer = created else { return nil }
            CVPixelBufferLockBaseAddress(buffer, [])
            defer { CVPixelBufferUnlockBaseAddress(buffer, []) }

            let size = CGSize(width: background.width, height: background.height)
            guard let context = CGContext(
                data: CVPixelBufferGetBaseAddress(buffer),
                width: background.width,
                height: background.height,
                bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            ) else { return nil }

            let bounds = CGRect(origin: .zero, size: size)
            context.draw(background, in: bounds)
            context.saveGState()
            // `ShareFireworks` draws from the top left, a bitmap context from the bottom left
            context.translateBy(x: 0, y: size.height)
            context.scaleBy(x: 1, y: -1)
            ShareFireworks.draw(at: time, in: context, size: size)
            context.restoreGState()
            context.draw(foreground, in: bounds)
            return buffer
        }
    }
}
