import Testing
@testable import BetterMouseCore

@Suite struct ScrollStyleTests {
    @Test func defaultIsSmooth() { #expect(ScrollStyle.detect(ScrollSettings()) == .smooth) }

    @Test func keyboardDefaultIsSmooth() { #expect(ScrollStyle.detect(.keyboardDefault) == .smooth) }

    @Test func eachPresetRoundTrips() {
        for p in ScrollStyle.presets {
            var s = ScrollSettings()
            p.apply(to: &s)
            #expect(ScrollStyle.detect(s) == p)
        }
    }

    @Test func applyKeepsDistanceAndDirection() {
        var s = ScrollSettings.keyboardDefault
        s.direction = .natural
        ScrollStyle.windows.apply(to: &s)
        #expect(s.linesPerStep == 2.4)
        #expect(s.direction == .natural)
    }

    @Test func tweakedTailIsCustom() {
        var s = ScrollSettings()
        s.fluidTailMs = 180
        #expect(ScrollStyle.detect(s) == .custom)
    }
}
