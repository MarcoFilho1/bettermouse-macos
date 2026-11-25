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

    /// Roda `a` em frames de 8 ms de `from` até `to`; devolve soma e o instante em que parou.
    private func run(_ a: inout ScrollAnimator, from: Double, to: Double) -> (sum: Double, endedAt: Double?) {
        var sum = 0.0, ended: Double? = nil
        var t = from
        while t <= to {
            sum += a.frame(at: t)
            if !a.isActive && ended == nil { ended = t }
            t += 8
        }
        return (sum, ended)
    }

    @Test func rateIsContinuousAcrossRetarget() {
        var a = ScrollAnimator(curve: ChromiumWindowsCurve(), durationMs: 200)
        a.addStep(pixels: 100, at: 0)
        var total = 0.0
        for t in stride(from: 8.0, through: 96, by: 8) { total += a.frame(at: t) }
        let before = a.frame(at: 104)   // taxa px/8 ms logo antes do passo
        total += before
        a.addStep(pixels: 100, at: 104)
        let after = a.frame(at: 112)    // taxa px/8 ms logo depois
        total += after
        #expect(before > 1)
        #expect(abs(after - before) / before < 0.2)
        total += run(&a, from: 120, to: 600).sum
        #expect(abs(total - 200) < 0.001)
    }

    @Test func fiveFastNotchesSumExactlyAndFinishEarly() {
        var a = ScrollAnimator(curve: ChromiumWindowsCurve(), durationMs: 200)
        var total = 0.0
        var t = 0.0
        for i in 0..<5 {
            a.addStep(pixels: 100, at: Double(i) * 16)
            total += a.frame(at: Double(i) * 16 + 8)
        }
        let lastStep = 64.0
        let r = run(&a, from: 80, to: 1000)
        total += r.sum
        t = r.endedAt ?? .infinity
        #expect(abs(total - 500) < 0.001)
        // Restante perto de 480 px: fator entre 0,5 e 0,6, bem abaixo dos 200 ms de um passo isolado.
        #expect(t - lastStep <= 200 * 0.6 + 8)
    }

    @Test func customDurationIsUsed() {
        var a = ScrollAnimator(curve: LinearCurve(), durationMs: 400)
        a.addStep(pixels: 100, at: 0)
        let half = a.frame(at: 200)
        #expect(abs(half - 50) < 0.001)
        #expect(a.isActive)
        _ = a.frame(at: 400)
        #expect(!a.isActive)
        var b = ScrollAnimator(curve: ChromiumWindowsCurve(), durationMs: 400)
        b.addStep(pixels: 100, at: 0)
        _ = b.frame(at: 399)
        #expect(b.isActive)
        _ = b.frame(at: 400)
        #expect(!b.isActive)
    }
}
