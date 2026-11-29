import CoreGraphics
import Foundation
import Testing
@testable import BetterMouseCore

@Suite struct LineQuantizerTests {
    @Test func emitsOnlyWholeLinesAndKeepsRemainder() {
        var q = LineQuantizer(pointsPerLine: 14)
        #expect(q.take(10) == 0)
        #expect(q.take(10) == 14)        // 20 → 1 linha, resto 6
        #expect(q.take(30) == 28)        // 36 → 2 linhas, resto 8
        #expect(q.take(-20) == 0)        // 8 - 20 = -12 → menos de uma linha
        #expect(q.take(-3) == -14)       // -15 → -1 linha, resto -1
    }

    @Test func negativeKeepsSign() {
        var q = LineQuantizer(pointsPerLine: 14)
        #expect(q.take(-13) == 0)
        #expect(q.take(-2) == -14)
    }

    /// Um passo de 100 pt em quadros dá 7 linhas (98 pt); sete passos dão 50 linhas exatas.
    @Test func notchGivesSevenLines() {
        var q = LineQuantizer(pointsPerLine: 14)
        var sum = 0.0
        for _ in 0..<7 { for _ in 0..<30 { sum += q.take(100.0 / 30) } }
        #expect(sum == 700)
    }

    @Test func resetDropsRemainder() {
        var q = LineQuantizer(pointsPerLine: 14)
        _ = q.take(13)
        q.reset()
        #expect(q.take(2) == 0)
        q.reset(pointsPerLine: 10)
        #expect(q.take(10) == 10)
    }
}

@Suite struct LineModeSettingsTests {
    @Test func terminalIsLineModeByDefault() {
        let s = ScrollSettings()
        #expect(s.lineModePoints(forBundleID: "com.apple.Terminal") == 14)
        #expect(s.lineModePoints(forBundleID: "com.google.Chrome") == nil)
        #expect(s.lineModePoints(forBundleID: nil) == nil)
    }

    @Test func zeroPointsPerLineDisables() {
        var s = ScrollSettings(); s.lineModePointsPerLine = 0
        #expect(s.lineModePoints(forBundleID: "com.apple.Terminal") == nil)
    }

    /// Ajustes gravados antes dos campos novos: decodifica com os padrões.
    @Test func decodingToleratesMissingFields() throws {
        let json = #"{"direction":"natural","linesPerStep":5}"#.data(using: .utf8)!
        let s = try JSONDecoder().decode(ScrollSettings.self, from: json)
        #expect(s.direction == .natural)
        #expect(s.linesPerStep == 5)
        #expect(s.lineModeApps == ["com.apple.Terminal", "com.evercraftlabs.Maestro"])
        #expect(s.lineModePointsPerLine == 14)
        #expect(s.gestureHoldMs == 250)
        #expect(try JSONDecoder().decode(ScrollSettings.self, from: Data("{}".utf8)) == ScrollSettings())
    }

    @Test func roundTripKeepsNewFields() throws {
        var s = ScrollSettings(); s.lineModeApps = ["a", "b"]; s.lineModePointsPerLine = 9
        #expect(try JSONDecoder().decode(ScrollSettings.self, from: JSONEncoder().encode(s)) == s)
    }
}

@Suite struct WindowHitTests {
    private let wins = [
        WindowSnapshot(ownerPID: 1, bounds: CGRect(x: 0, y: 0, width: 50, height: 50), alpha: 0),     // invisível
        WindowSnapshot(ownerPID: 9, bounds: CGRect(x: 0, y: 0, width: 50, height: 50), alpha: 1),     // o próprio app
        WindowSnapshot(ownerPID: 2, bounds: CGRect(x: 0, y: 0, width: 100, height: 100), alpha: 1),
        WindowSnapshot(ownerPID: 3, bounds: CGRect(x: 0, y: 0, width: 500, height: 500), alpha: 1),
    ]

    @Test func topmostVisibleWins() {
        #expect(WindowHit.ownerPID(at: CGPoint(x: 10, y: 10), in: wins, excluding: 9) == 2)
        #expect(WindowHit.ownerPID(at: CGPoint(x: 10, y: 10), in: wins) == 9)
        #expect(WindowHit.ownerPID(at: CGPoint(x: 200, y: 200), in: wins) == 3)
        #expect(WindowHit.ownerPID(at: CGPoint(x: 900, y: 900), in: wins) == nil)
    }
}
