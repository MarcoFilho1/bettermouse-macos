import Testing
@testable import BetterMouseCore

@Test func rapooSpeedMatchesLinearMouse() {
    #expect(PointerSpeed.ioFixed(PointerSpeed.resolution(fromSpeed: 0.5105)) == 4_976_000)
}

@Test func silakkaSpeedMatchesLinearMouse() {
    #expect(PointerSpeed.ioFixed(PointerSpeed.resolution(fromSpeed: 0.6323)) == 4_067_043)
}
