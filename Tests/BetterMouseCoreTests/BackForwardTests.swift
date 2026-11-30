import Testing
@testable import BetterMouseCore

@Suite struct BackForwardTests {
    @Test func safariBackIsSwipe() {
        #expect(BackForward.decide(button: 3, isDown: true, targetBundleID: "com.apple.Safari", enabled: true) == .swipe(.left))
    }
    @Test func safariBackUpIsSwallowed() {
        #expect(BackForward.decide(button: 3, isDown: false, targetBundleID: "com.apple.Safari", enabled: true) == .swallow)
    }
    @Test func chromeKeepsButton() {
        #expect(BackForward.decide(button: 3, isDown: true, targetBundleID: "com.google.Chrome", enabled: true) == .passThrough)
    }
    @Test func forwardIsRightSwipe() {
        #expect(BackForward.decide(button: 4, isDown: true, targetBundleID: "com.apple.finder", enabled: true) == .swipe(.right))
    }
    @Test func disabledPassesThrough() {
        #expect(BackForward.decide(button: 3, isDown: true, targetBundleID: "com.apple.Safari", enabled: false) == .passThrough)
    }
    @Test func otherButtonsPassThrough() {
        #expect(BackForward.decide(button: 2, isDown: true, targetBundleID: "com.apple.Safari", enabled: true) == .passThrough)
    }
    @Test func unknownAppPassesThrough() {
        #expect(BackForward.decide(button: 3, isDown: true, targetBundleID: nil, enabled: true) == .passThrough)
    }
    @Test func prefixPatternMatchesForkLift() {
        #expect(BackForward.decide(button: 4, isDown: true, targetBundleID: "com.binarynights.ForkLift-3", enabled: true) == .swipe(.right))
    }
    @Test func firefoxExactMatchOnly() {
        #expect(BackForward.decide(button: 3, isDown: true, targetBundleID: "org.mozilla.firefoxdeveloperedition", enabled: true) == .passThrough)
    }
    /// Tela remota repassa os botões para o outro Mac: nada de gesto.
    @Test func screenSharingKeepsTheButton() {
        #expect(BackForward.decide(button: 3, isDown: true, targetBundleID: "com.apple.ScreenSharing", enabled: true) == .passThrough)
    }
}
