import Testing
@testable import BetterMouseCore

@Suite struct FluidAnimatorTests {
    private func run(_ a: inout FluidAnimator, from: Double, to: Double, frameMs: Double = 1000.0 / 120) -> [Double] {
        var out: [Double] = []
        var t = from
        while t <= to { out.append(a.frame(at: t)); t += frameMs }
        return out
    }

    @Test func deliversExactDistanceAndStops() {
        var a = FluidAnimator()
        a.addStep(pixels: 100, at: 0)
        let deltas = run(&a, from: 0, to: 3000)
        #expect(abs(deltas.reduce(0, +) - 100) < 1e-9)
        #expect(!a.isActive)
    }

    @Test func hasLongTailAndFastStart() {
        var a = FluidAnimator(attackMs: 30, tailMs: 130)
        a.addStep(pixels: 100, at: 0)
        var pos = 0.0, t = 0.0
        var at50 = 0.0, at250 = 0.0
        while t <= 400 {
            pos += a.frame(at: t)
            if t <= 50 { at50 = pos }
            if t <= 250 { at250 = pos }
            t += 1000.0 / 120
        }
        #expect(at50 > 5)          // começa a andar logo
        #expect(at250 < 95)        // ainda está na cauda depois de 250 ms (o Chromium já parou em 200)
    }

    @Test func oppositeStepBrakesImmediately() {
        var a = FluidAnimator()
        a.addStep(pixels: 300, at: 0)
        _ = run(&a, from: 0, to: 50)
        _ = a.frame(at: 50)
        a.addStep(pixels: -100, at: 50)
        let next = a.frame(at: 60)
        #expect(next < 0)          // já anda para o outro lado
    }

    @Test func heldStepsKeepVelocitySteady() {
        // Tecla segurada: um passo de 80 px a cada 81 ms.
        var a = FluidAnimator()
        var t = 0.0, nextStep = 0.0
        var speeds: [Double] = []
        let frame = 1000.0 / 120
        while t < 3000 {
            while nextStep <= t { a.addStep(pixels: 80, at: nextStep); nextStep += 81 }
            let d = a.frame(at: t)
            if t > 1500 { speeds.append(d / frame) }
            t += frame
        }
        let ripple = (speeds.max()! - speeds.min()!) / (speeds.max()! + speeds.min()!)
        #expect(ripple < 0.15)
    }
}

@Suite struct TrajectoryTests {
    @Test func endsAtExactDistance() {
        let s = ScrollSettings()
        let path = s.trajectory(stepTimes: [0, 120, 240], durationMs: 2000)
        #expect(abs(path.last! - 3 * s.pixelsPerStep) < 1e-6)
    }

    @Test func instantJumps() {
        var s = ScrollSettings(); s.animated = false
        let path = s.trajectory(stepTimes: [0], durationMs: 20)
        #expect(path.first == s.pixelsPerStep)
    }
}
