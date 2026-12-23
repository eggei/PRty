import AppKit
import Testing

@testable import prty

@Suite struct TheDance {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private var dances: [Dance] { Raccoon.allCases.map(\.dance) }

    @Test func itGoesOnWhileTheListIsOpen() {
        for dance in dances {
            #expect(dance.end(from: start, pinnedAt: nil) == nil)
            #expect(dance.frame(at: start + 3600.01, from: start, until: nil) != nil)
        }
    }

    @Test func aPinnedListComesToRestAtTheEndOfARound() throws {
        // Pinned from the start, and after a while.
        for wait in [0, 7.3, 600] {
            for dance in dances {
                let end = try #require(dance.end(from: start, pinnedAt: start + wait))
                #expect((15...20.01).contains(end.timeIntervalSince(start) - wait))
                #expect(dance.frame(at: end - dance.step / 2, from: start, until: end) == dance.frames - 1)
                #expect(dance.frame(at: end + 0.01, from: start, until: end) == nil)
            }
        }
    }

    /// The bump of the belly is only steady if no frame is skipped and none shows twice.
    @Test func everyFrameComesOnceAndThenNothingMoreIsDrawn() throws {
        for dance in dances {
            let end = try #require(dance.end(from: start, pinnedAt: start))
            let frames = dance.beats(after: start, from: start, until: end).map {
                dance.frame(at: $0, from: start, until: end)
            }
            let rounds = (frames.count - 1) / dance.frames
            #expect(frames == (0..<rounds * dance.frames).map { $0 % dance.frames } + [nil])
            // A list that was busy for a moment goes on with the frame of now.
            let late = dance.beats(after: start + 1.01, from: start, until: end).first { _ in true }
            #expect(try #require(late) <= start + 1.01 && late! > start + 1.01 - dance.step)
        }
    }

    @MainActor @Test func thePicturesOfAllFramesAreThere() {
        for raccoon in Raccoon.allCases {
            for isDark in [false, true] {
                for frame in 0..<raccoon.dance.frames {
                    let picture = raccoon.picture(frame, isDark: isDark)
                    #expect(picture?.width == 180 && picture?.height == 184)
                }
            }
        }
    }
}
