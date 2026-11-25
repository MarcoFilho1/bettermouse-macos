import Testing
@testable import BetterMouseCore

@Suite struct ScrollAnimatorTests {
    @Test func oneStepSumsExactlyToStepDistance() {
        var a = ScrollAnimator(curve: LinearCurve(), durationMs: 150)
        a.addStep(pixels: 100, at: 0)
        let total = stride(from: 8.0, through: 200, by: 8).reduce(0.0) { $0 + a.frame(at: $1) }
        #expect(abs(total - 100) < 0.001)
        #expect(!a.isActive)
    }
    @Test func stepsDuringAnimationAccumulate() {
        var a = ScrollAnimator(curve: ChromiumWindowsCurve(), durationMs: 150)
        a.addStep(pixels: 100, at: 0)
        var total = a.frame(at: 50)
        a.addStep(pixels: 100, at: 50)
        total += stride(from: 58.0, through: 400, by: 8).reduce(0.0) { $0 + a.frame(at: $1) }
        #expect(abs(total - 200) < 0.001)
    }
    @Test func stopDiscardsRemainder() {
        var a = ScrollAnimator(curve: LinearCurve(), durationMs: 150)
        a.addStep(pixels: 100, at: 0)
        _ = a.frame(at: 75)
        a.stop()
        #expect(!a.isActive)
        #expect(a.frame(at: 200) == 0)
    }
    @Test func negativeStepsScrollBack() {
        var a = ScrollAnimator(curve: LinearCurve(), durationMs: 150)
        a.addStep(pixels: -100, at: 0)
        let total = stride(from: 8.0, through: 200, by: 8).reduce(0.0) { $0 + a.frame(at: $1) }
        #expect(abs(total + 100) < 0.001)
    }
    @Test func chromiumCurveEndpoints() {
        let c = ChromiumWindowsCurve()
        #expect(c.progress(at: 0) == 0); #expect(abs(c.progress(at: 1) - 1) < 1e-9)
    }
    @Test func chromiumCurveIsMonotonicAndSymmetric() {
        let c = ChromiumWindowsCurve()
        var last = 0.0
        for i in 1...100 {
            let p = c.progress(at: Double(i) / 100)
            #expect(p >= last); last = p
        }
        #expect(abs(c.progress(at: 0.5) - 0.5) < 1e-6)
    }
    @Test func chromiumDurationRuleShrinksWithDistance() {
        let c = ChromiumWindowsCurve()
        #expect(c.durationFactor(forDistance: 100) == 1)
        #expect(c.durationFactor(forDistance: 120) == 1)
        #expect(abs(c.durationFactor(forDistance: 300) - 0.75) < 1e-9)
        #expect(c.durationFactor(forDistance: 480) == 0.5)
        #expect(c.durationFactor(forDistance: 5000) == 0.5)
    }
}
