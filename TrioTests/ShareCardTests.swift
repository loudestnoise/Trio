import AVFoundation
import Foundation
import Testing

@testable import Trio

@Suite("Share Card Tests") struct ShareCardTests {
    private func themes(_ year: Int, _ month: Int, _ day: Int) -> [ShareTheme] {
        let calendar = Calendar(identifier: .gregorian)
        return ShareTheme.available(on: calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!)
    }

    @Test("New Year's Eve is offered through January 1") func testNewYearAvailability() {
        #expect(!themes(2026, 11, 15).contains(.newYear))
        #expect(themes(2026, 11, 16).contains(.newYear))
        #expect(themes(2026, 12, 31) == [.newYear])
        #expect(themes(2027, 1, 1) == [.newYear])
        #expect(themes(2027, 1, 2).isEmpty)
    }

    @Test("Other themes still end on their holiday") func testOtherThemesUnchanged() {
        #expect(themes(2026, 10, 31).contains(.halloween))
        #expect(!themes(2026, 11, 1).contains(.halloween))
        #expect(themes(2026, 12, 25) == [.christmas, .newYear])
        #expect(themes(2026, 12, 26) == [.newYear])
    }

    private func frame(at time: Double) -> Data {
        let context = CGContext(
            data: nil, width: 180, height: 225, bitsPerComponent: 8, bytesPerRow: 720,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ShareFireworks.draw(at: time, in: context, size: CGSize(width: 180, height: 225))
        return Data(bytes: context.data!, count: 720 * 225)
    }

    @Test("The fireworks loop without a jump") func testFireworksLoop() {
        #expect(frame(at: 0.25) == frame(at: 0.25 + ShareFireworks.loopDuration))
        #expect(frame(at: 1.5) != frame(at: 2.5))
    }

    @Test("The video is one loop long and as large as the card") func testVideo() async throws {
        let context = CGContext(
            data: nil, width: 360, height: 450, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let image = context.makeImage()!
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: url) }

        try await ShareCardVideo.write(background: image, foreground: image, to: url)

        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let size = try await track.load(.naturalSize)
        #expect(abs(duration - ShareFireworks.loopDuration) < 0.05)
        #expect(size == CGSize(width: 360, height: 450))
    }
}
