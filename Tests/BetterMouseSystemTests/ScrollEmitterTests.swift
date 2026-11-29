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
