import Testing
@testable import BetterMouseCore

private let s = ScrollSettings()

private func wheel(y: Int = 0, x: Int = 0, inverted: Bool = false, shift: Bool = false,
                   command: Bool = false, control: Bool = false, option: Bool = false) -> ScrollInput {
    ScrollInput(isContinuous: false, hasPhase: false, hasMomentum: false, isOwnEvent: false,
                lineDeltaY: y, lineDeltaX: x, invertedFromDevice: inverted,
                shift: shift, command: command, control: control, option: option)
}

private func classify(_ i: ScrollInput, _ st: ScrollSettings = s) -> ScrollAction {
    ScrollClassifier.classify(i, settings: st, paused: false)
}

@Suite struct ScrollClassifierTests {
    @Test func trackpadPassesThrough() {
        var i = wheel(y: -1); i.isContinuous = true; i.hasPhase = true
        #expect(classify(i) == .passThrough)
    }
    @Test func momentumPassesThrough() {
        var i = wheel(y: -1); i.hasMomentum = true
        #expect(classify(i) == .passThrough)
    }
    @Test func ownEventsPassThrough() {
        var i = wheel(y: -1); i.isOwnEvent = true
        #expect(classify(i) == .passThrough)
    }
    @Test func pausedPassesThrough() {
        #expect(ScrollClassifier.classify(wheel(y: -1), settings: s, paused: true) == .passThrough)
    }
    @Test func wheelBecomesSmoothVertical() {
        #expect(classify(wheel(y: -1)) == .smooth(steps: 1, axis: .vertical))
    }
    @Test func naturalDirectionKeepsSign() {
        var n = s; n.direction = .natural
        #expect(classify(wheel(y: -1), n) == .smooth(steps: -1, axis: .vertical))
    }
    @Test func invertedFromDeviceNormalizesWindows() {
        #expect(classify(wheel(y: 1, inverted: true)) == .smooth(steps: 1, axis: .vertical))
    }
    @Test func invertedFromDeviceNormalizesNatural() {
        var n = s; n.direction = .natural
        #expect(classify(wheel(y: 1, inverted: true), n) == .smooth(steps: -1, axis: .vertical))
    }
    @Test func oneStepPerEvent() {
        #expect(classify(wheel(y: -4)) == .smooth(steps: 1, axis: .vertical))
        #expect(classify(wheel(y: 6)) == .smooth(steps: -1, axis: .vertical))
    }
    @Test func commandWheelIsFlipOnly() {
        #expect(classify(wheel(y: -1, inverted: true, command: true)) == .flipOnly)
    }
    @Test func controlAndOptionAreFlipOnly() {
        #expect(classify(wheel(y: -1, inverted: true, control: true)) == .flipOnly)
        #expect(classify(wheel(y: -1, inverted: true, option: true)) == .flipOnly)
    }
    @Test func modifiersSmoothWhenSettingOff() {
        var m = s; m.modifiersSkipAnimation = false
        #expect(classify(wheel(y: -1, command: true), m) == .smooth(steps: 1, axis: .vertical))
    }
    @Test func shiftWheelIsHorizontal() {
        #expect(classify(wheel(y: -1, shift: true)) == .smooth(steps: 1, axis: .horizontal))
    }
    @Test func shiftWheelOnHorizontalAxisIsHorizontal() {
        #expect(classify(wheel(x: -1, shift: true)) == .smooth(steps: 1, axis: .horizontal))
    }
    @Test func shiftOffKeepsVertical() {
        var o = s; o.shiftMakesHorizontal = false
        #expect(classify(wheel(y: -1, shift: true), o) == .smooth(steps: 1, axis: .vertical))
    }
    /// Horizontal sem shift (roda inclinada, teclado QMK): suave como o vertical, um passo por evento.
    @Test func horizontalWheelBecomesSmooth() {
        #expect(classify(wheel(x: -1)) == .smooth(steps: 1, axis: .horizontal))
        #expect(classify(wheel(x: 1)) == .smooth(steps: -1, axis: .horizontal))
        #expect(classify(wheel(x: -5)) == .smooth(steps: 1, axis: .horizontal))
    }
    @Test func horizontalNaturalInversionNormalizes() {
        #expect(classify(wheel(x: 1, inverted: true)) == .smooth(steps: 1, axis: .horizontal))
        var n = s; n.direction = .natural
        #expect(classify(wheel(x: 1, inverted: true), n) == .smooth(steps: -1, axis: .horizontal))
        #expect(classify(wheel(x: -1), n) == .smooth(steps: -1, axis: .horizontal))
    }
    @Test func horizontalWithModifierIsFlipOnly() {
        #expect(classify(wheel(x: 1, inverted: true, command: true)) == .flipOnly)
        #expect(classify(wheel(x: 1, inverted: false, command: true)) == .passThrough)
    }
    @Test func horizontalAnimationOffFollowsSameFlipRule() {
        var o = s; o.animated = false
        #expect(classify(wheel(x: 1, inverted: true), o) == .flipOnly)
        #expect(classify(wheel(x: 1, inverted: false), o) == .passThrough)
    }
    @Test func zeroDeltaPassesThrough() {
        #expect(classify(wheel()) == .passThrough)
    }
    @Test func animationOffIsFlipOnly() {
        var o = s; o.animated = false
        #expect(classify(wheel(y: -1, inverted: true), o) == .flipOnly)
    }
    @Test func animationOffPassesWhenSystemAlreadyMatches() {
        var o = s; o.animated = false
        #expect(classify(wheel(y: -1, inverted: false), o) == .passThrough)
        o.direction = .natural
        #expect(classify(wheel(y: -1, inverted: true), o) == .passThrough)
        #expect(classify(wheel(y: -1, inverted: false), o) == .flipOnly)
    }
    @Test func bothAxesWithoutShiftAreDiagonal() {
        // Teclado com cima + lado: um evento com os dois eixos.
        #expect(classify(wheel(y: -1, x: -1)) == .diagonal(vertical: 1, horizontal: 1))
        #expect(classify(wheel(y: 1, x: -1, inverted: true)) == .diagonal(vertical: 1, horizontal: -1))
    }
    @Test func shiftWithBothAxesStaysHorizontal() {
        #expect(classify(wheel(y: -1, x: -1, shift: true)) == .smooth(steps: 1, axis: .horizontal))
    }
}
