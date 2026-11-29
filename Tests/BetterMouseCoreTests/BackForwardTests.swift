import Testing
@testable import BetterMouseCore

@Suite struct BackForwardTests {
    @Test func safariBackIsSwipe() {
        #expect(BackForward.decide(button: 3, isDown: true, frontmostBundleID: "com.apple.Safari", enabled: true) == .swipe(.left))
    }
    @Test func safariBackUpIsSwallowed() {
        #expect(BackForward.decide(button: 3, isDown: false, frontmostBundleID: "com.apple.Safari", enabled: true) == .swallow)
    }
    @Test func chromeKeepsButton() {
        #expect(BackForward.decide(button: 3, isDown: true, frontmostBundleID: "com.google.Chrome", enabled: true) == .passThrough)
    }
    @Test func forwardIsRightSwipe() {
        #expect(BackForward.decide(button: 4, isDown: true, frontmostBundleID: "com.apple.finder", enabled: true) == .swipe(.right))
    }
    @Test func disabledPassesThrough() {
        #expect(BackForward.decide(button: 3, isDown: true, frontmostBundleID: "com.apple.Safari", enabled: false) == .passThrough)
    }
    @Test func otherButtonsPassThrough() {
        #expect(BackForward.decide(button: 2, isDown: true, frontmostBundleID: "com.apple.Safari", enabled: true) == .passThrough)
    }
    @Test func unknownAppPassesThrough() {
        #expect(BackForward.decide(button: 3, isDown: true, frontmostBundleID: nil, enabled: true) == .passThrough)
    }
    @Test func prefixPatternMatchesForkLift() {
        #expect(BackForward.decide(button: 4, isDown: true, frontmostBundleID: "com.binarynights.ForkLift-3", enabled: true) == .swipe(.right))
    }
    @Test func firefoxExactMatchOnly() {
        #expect(BackForward.decide(button: 3, isDown: true, frontmostBundleID: "org.mozilla.firefoxdeveloperedition", enabled: true) == .passThrough)
    }
}
