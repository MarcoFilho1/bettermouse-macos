import Testing
@testable import BetterMouseCore

@Suite struct PhaseSequencerTests {
    @Test func gestureIsBeganChangedEnded() {
        var s = PhaseSequencer()
        #expect(s.next(dx: 0, dy: 10, animatorActive: true) == [.init(phase: .began, dx: 0, dy: 10)])
        #expect(s.next(dx: 0, dy: 10, animatorActive: true) == [.init(phase: .changed, dx: 0, dy: 10)])
        #expect(s.next(dx: 0, dy: 5, animatorActive: false) == [.init(phase: .changed, dx: 0, dy: 5), .init(phase: .ended, dx: 0, dy: 0)])
        #expect(!s.gestureOpen)
    }
    @Test func interruptClosesOpenGestureOnce() {
        var s = PhaseSequencer()
        _ = s.next(dx: 0, dy: 10, animatorActive: true)
        #expect(s.interrupt() == [.init(phase: .ended, dx: 0, dy: 0)])
        #expect(s.interrupt() == [])
    }
    @Test func fastNotchesExtendOneGesture() {   // Foco da revisão 3
        var s = PhaseSequencer()
        let phases = (0..<20).flatMap { _ in s.next(dx: 0, dy: 7, animatorActive: true) }.map(\.phase)
        #expect(phases.filter { $0 == .began }.count == 1)
        #expect(!phases.contains(.ended))
    }
    @Test func zeroDeltaWhileIdleEmitsNothing() {
        var s = PhaseSequencer()
        #expect(s.next(dx: 0, dy: 0, animatorActive: false) == [])
    }
}
