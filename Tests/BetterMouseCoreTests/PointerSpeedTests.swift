import Testing
@testable import BetterMouseCore

@Test func rapooSpeedMatchesLinearMouse() {
    #expect(PointerSpeed.ioFixed(PointerSpeed.resolution(fromSpeed: 0.5105)) == 4_976_000)
}

@Test func silakkaSpeedMatchesLinearMouse() {
    #expect(PointerSpeed.ioFixed(PointerSpeed.resolution(fromSpeed: 0.6323)) == 4_067_043)
}

@Test func ioFixedRejectsNonFiniteAndOutOfRange() {
    #expect(PointerSpeed.ioFixed(.nan) == nil)
    #expect(PointerSpeed.ioFixed(.infinity) == nil)
    #expect(PointerSpeed.ioFixed(-.infinity) == nil)
    #expect(PointerSpeed.ioFixed(1e12) == nil)
    #expect(PointerSpeed.ioFixed(-0.5) == -32_768)   // trunca para zero, como IOFixed(x * 65536)
}
