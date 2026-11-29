import CoreGraphics
import Testing
import BetterMouseCore
@testable import BetterMouseSystem

@Suite struct ScrollEmitterTests {
    @Test func scrollEventCarriesPhaseAndMarker() {
        let e = ScrollEmitter(post: { _ in }).makeScrollEvent(.init(phase: .began, dx: 0, dy: 12), flags: [])
        #expect(e.getIntegerValueField(.scrollWheelEventIsContinuous) == 1)
        #expect(e.getIntegerValueField(.scrollWheelEventScrollPhase) == Int64(CGScrollPhase.began.rawValue))
        #expect(e.getIntegerValueField(.scrollWheelEventMomentumPhase) == 0)
        #expect(e.getIntegerValueField(.eventSourceUserData) == ownEventMarker)
        #expect(e.getDoubleValueField(.scrollWheelEventPointDeltaAxis1) != 0)
    }

    @Test func endedHasZeroDelta() {
        let e = ScrollEmitter(post: { _ in }).makeScrollEvent(.init(phase: .ended, dx: 0, dy: 0), flags: [])
        #expect(e.getDoubleValueField(.scrollWheelEventPointDeltaAxis1) == 0)
        #expect(e.getIntegerValueField(.scrollWheelEventScrollPhase) == Int64(CGScrollPhase.ended.rawValue))
    }

    @Test func beganPostsGestureCompanionsBeforeScroll() {
        var types: [UInt32] = []
        ScrollEmitter(post: { types.append($0.type.rawValue) }).emit(.init(phase: .began, dx: 0, dy: 12), flags: [])
        #expect(types.count == 4)
        #expect(types.last == CGEventType.scrollWheel.rawValue)
        #expect(types.dropLast().allSatisfy { $0 == 29 })
    }

    @Test func endedPostsSeriesEndedAfterGesture() {
        var posted: [CGEvent] = []
        let em = ScrollEmitter(post: { posted.append($0) })
        em.emit(.init(phase: .began, dx: 0, dy: 12), flags: [])
        posted.removeAll()
        em.emit(.init(phase: .ended, dx: 0, dy: 0), flags: [])
        #expect(posted.count == 3)   // gesto ended, série terminada, rolagem ended
        #expect(posted.last?.type == .scrollWheel)
        #expect(posted.allSatisfy { $0.getIntegerValueField(.eventSourceUserData) == ownEventMarker })
    }

    @Test func subPixelRemaindersSumToRealDistance() {
        var sum = 0.0
        let em = ScrollEmitter(post: { e in
            if e.type == .scrollWheel { sum += e.getDoubleValueField(.scrollWheelEventPointDeltaAxis1) }
        })
        em.emit(.init(phase: .began, dx: 0, dy: 0.4), flags: [])
        for _ in 0..<9 { em.emit(.init(phase: .changed, dx: 0, dy: 0.4), flags: []) }
        #expect(sum == 4)
    }

    @Test func flipInvertsAllDeltaFields() {
        let src = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: 1, wheel2: 2, wheel3: 0)!
        src.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: 10)
        src.setDoubleValueField(.scrollWheelEventPointDeltaAxis2, value: 20)
        src.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: 1.5)
        src.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: 2.5)
        let fields: [CGEventField] = [
            .scrollWheelEventPointDeltaAxis1, .scrollWheelEventPointDeltaAxis2,
            .scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis2,
        ]
        let before = fields.map { src.getDoubleValueField($0) }
        #expect(before.allSatisfy { $0 != 0 })
        let f = ScrollEmitter(post: { _ in }).flip(src)
        #expect(f.getIntegerValueField(.scrollWheelEventDeltaAxis1) == -1)
        #expect(f.getIntegerValueField(.scrollWheelEventDeltaAxis2) == -2)
        #expect(fields.map { f.getDoubleValueField($0) } == before.map { -$0 })
    }

    @Test func navigationSwipePostsBeganAndEnded() {
        var posted: [CGEvent] = []
        NavigationSwipe.post(.left, using: { posted.append($0) })
        #expect(posted.count == 2)
        #expect(posted.allSatisfy { $0.type.rawValue == 29 })
    }
}

@Suite struct ScrollEmitterFieldTests {
    private func event(_ dy: Double, dx: Double = 0, linePoints: Double? = nil) -> CGEvent {
        ScrollEmitter(post: { _ in }).makeScrollEvent(.init(phase: .changed, dx: dx, dy: dy), flags: [],
                                                     linePoints: linePoints)
    }

    /// Ponto fixo = ponto / 10, como um aparelho real (o Terminal lê esse campo).
    @Test func fixedIsPointOverTen() {
        let e = event(44, dx: -11)
        #expect(e.getDoubleValueField(.scrollWheelEventPointDeltaAxis1) == 44)
        #expect(abs(e.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1) - 4.4) < 0.001)
        #expect(e.getDoubleValueField(.scrollWheelEventPointDeltaAxis2) == -11)
        #expect(abs(e.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2) - -1.1) < 0.001)
    }

    /// Campo de linha: sinal do movimento, no mínimo 1, parte inteira do ponto fixo.
    @Test func lineFieldFollowsFixed() {
        #expect(event(44).getIntegerValueField(.scrollWheelEventDeltaAxis1) == 4)
        #expect(event(3).getIntegerValueField(.scrollWheelEventDeltaAxis1) == 1)
        #expect(event(-3).getIntegerValueField(.scrollWheelEventDeltaAxis1) == -1)
        #expect(event(0).getIntegerValueField(.scrollWheelEventDeltaAxis1) == 0)
        #expect(event(0, dx: -25).getIntegerValueField(.scrollWheelEventDeltaAxis2) == -2)
    }

    @Test func lineFieldRule() {
        #expect(ScrollEmitter.lineField(fixed: 0) == 0)
        #expect(ScrollEmitter.lineField(fixed: 0.2) == 1)
        #expect(ScrollEmitter.lineField(fixed: -0.2) == -1)
        #expect(ScrollEmitter.lineField(fixed: 7.9) == 7)
    }
}
