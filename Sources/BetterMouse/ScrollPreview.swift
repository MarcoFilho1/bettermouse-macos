import BetterMouseCore
import SwiftUI

/// Curva de posição de um passo da roda, desenhada a partir do animador real.
/// Usada nos cartões de estilo: sobe rápido e assenta devagar (fluida), para seco (Windows), pula (sem animação).
struct StyleCurve: View {
    let settings: ScrollSettings
    var color: Color = .accentColor

    var body: some View {
        Canvas { ctx, size in
            let total = 600.0
            let path = settings.trajectory(stepTimes: [40], durationMs: total, stepMs: 6)
            let end = max(path.last ?? 1, 1)
            var line = Path()
            for (i, p) in path.enumerated() {
                let x = size.width * CGFloat(Double(i) * 6 / total)
                let y = size.height - size.height * CGFloat(p / end)
                if i == 0 { line.move(to: CGPoint(x: x, y: y)) } else { line.addLine(to: CGPoint(x: x, y: y)) }
            }
            var base = Path()
            base.move(to: CGPoint(x: 0, y: size.height)); base.addLine(to: CGPoint(x: size.width, y: size.height))
            ctx.stroke(base, with: .color(.secondary.opacity(0.35)), lineWidth: 1)
            ctx.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

/// Prévia ao vivo: uma página de exemplo rola 3 passos da roda com os ajustes atuais.
/// Roda de novo ao clicar em "Testar" e sempre que os ajustes de animação mudam.
struct ScrollPreview: View {
    let settings: ScrollSettings
    @State private var start = Date.distantPast
    @State private var path: [Double] = []

    private static let stepTimes: [Double] = [0, 110, 220]
    private static let total = 1600.0
    private static let stepMs = 4.0

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            TimelineView(.animation(paused: Date().timeIntervalSince(start) * 1000 > Self.total + 100)) { tl in
                page(offset: offset(at: tl.date))
            }
            .frame(width: 210, height: 118)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.separator))
            .accessibilityLabel("Prévia da rolagem")

            VStack(alignment: .leading, spacing: 8) {
                Text("Prévia")
                    .font(.headline)
                Text("A página ao lado rola 3 passos da roda com estes ajustes.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Testar de novo") { run() }
                    .controlSize(.small)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .onAppear { run() }
        .onChange(of: key) { run() }
    }

    /// Só o que muda o movimento dispara a prévia de novo.
    private var key: [Double] {
        [settings.animated ? 1 : 0, settings.fluidAttackMs, settings.fluidTailMs, settings.durationMs,
         settings.pixelsPerStep, settings.curve == .fluid ? 0 : (settings.curve == .linear ? 1 : 2)]
    }

    private func run() {
        path = settings.trajectory(stepTimes: Self.stepTimes, durationMs: Self.total, stepMs: Self.stepMs)
        start = Date()
    }

    private func offset(at date: Date) -> Double {
        guard !path.isEmpty else { return 0 }
        let ms = date.timeIntervalSince(start) * 1000
        let i = min(max(Int(ms / Self.stepMs), 0), path.count - 1)
        return path[i]
    }

    /// Página de exemplo: título e linhas de texto em blocos que se repetem.
    private func page(offset: Double) -> some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(nsColor: .textBackgroundColor)))
            let block = 132.0
            let shift = offset.truncatingRemainder(dividingBy: block)
            var y = -shift
            var row = Int(offset / block)
            while y < size.height {
                let widths: [CGFloat] = row % 2 == 0 ? [0.55, 0.9, 0.82, 0.88, 0.6] : [0.4, 0.86, 0.92, 0.7, 0.8]
                ctx.fill(Path(roundedRect: CGRect(x: 14, y: y + 12, width: (size.width - 28) * widths[0], height: 9),
                              cornerRadius: 3), with: .color(.primary.opacity(0.35)))
                for (j, w) in widths.dropFirst().enumerated() {
                    let r = CGRect(x: 14, y: y + 34 + CGFloat(j) * 20, width: (size.width - 28) * w, height: 6)
                    ctx.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(.primary.opacity(0.18)))
                }
                y += block
                row += 1
            }
        }
    }
}
