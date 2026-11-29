import Testing
@testable import BetterMouseCore

struct HoldAccelerationTests {
    @Test func firstStepHasNoGain() {
        var h = HoldAcceleration()
        #expect(h.gain(at: 0, sign: 1) == 1)
    }
    @Test func holdingRampsUpToMaxAndStops() {
        var h = HoldAcceleration(maxGain: 2, rampMs: 1500, continueMs: 150)
        var g = 1.0
        for i in 0...40 { g = h.gain(at: Double(i) * 81, sign: 1) }   // ~3,2 s segurando
        #expect(g == 2)
        var mid = HoldAcceleration(maxGain: 2, rampMs: 1500, continueMs: 150)
        var m = 1.0
        for i in 0...9 { m = mid.gain(at: Double(i) * 81, sign: 1) }    // 729 ms
        #expect(abs(m - (1 + 729.0 / 1500)) < 1e-9)
    }
    @Test func pauseResets() {
        var h = HoldAcceleration()
        for i in 0...20 { _ = h.gain(at: Double(i) * 81, sign: 1) }
        #expect(h.gain(at: 20 * 81 + 400, sign: 1) == 1)
    }
    @Test func directionChangeResets() {
        var h = HoldAcceleration()
        for i in 0...20 { _ = h.gain(at: Double(i) * 81, sign: 1) }
        #expect(h.gain(at: 21 * 81, sign: -1) == 1)
    }
    @Test func maxGainOneDisables() {
        var h = HoldAcceleration(maxGain: 1)
        for i in 0...40 { #expect(h.gain(at: Double(i) * 81, sign: 1) == 1) }
    }
}
