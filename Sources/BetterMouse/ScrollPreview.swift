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

/// Texto de exemplo com linhas numeradas: a mesma altura de linha na prévia e na área de teste,
/// para a distância ficar visível ("3 passos = 9 linhas").
private enum SampleText {
    static let lineHeight: CGFloat = 100.0 / 3   // 1 linha da roda = 33,3 px, como no motor
    static let count = 80

    static func row(_ n: Int) -> some View {
        HStack(spacing: 10) {
            Text("\(n)")
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(.tertiary)
                .frame(width: 22, alignment: .trailing)
            Text(n % 5 == 1 ? "Linha \(n)" : "Linha \(n) do texto de exemplo")
                .font(.system(size: 12, weight: n % 5 == 1 ? .semibold : .regular))
                .foregroundStyle(n % 5 == 1 ? .primary : .secondary)
            Spacer(minLength: 0)
        }
        .frame(height: lineHeight)
        .padding(.horizontal, 10)
    }
}

/// Prévia ao vivo: o texto rola 3 passos da roda com os ajustes atuais (o mesmo animador do motor).
/// Roda ao abrir, pelo botão e quando um ajuste de movimento para de mudar por 300 ms.
/// Com "Reduzir movimento" ligado, só roda pelo botão.
struct ScrollPreview: View {
    let settings: ScrollSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.distantPast
    @State private var path: [Double] = []
    @State private var pending: DispatchWorkItem?
    @State private var playing = false
    @State private var stopWork: DispatchWorkItem?

    private static let stepTimes: [Double] = [0, 110, 220]
    private static let total = 1600.0
    private static let stepMs = 4.0

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            box(title: "Prévia: 3 passos da roda") {
                TimelineView(.animation(paused: !playing)) { tl in
                    Color.clear.overlay(alignment: .top) {
                        VStack(spacing: 0) {
                            ForEach(1...14, id: \.self) { SampleText.row($0) }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .offset(y: -offset(at: tl.date))
                    }
                }
                .clipped()
                .accessibilityHidden(true)
            } footer: {
                Button("Ver de novo") { run() }.controlSize(.small)
            }

            box(title: "Role aqui com o seu mouse") {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(1...SampleText.count, id: \.self) { SampleText.row($0) }
                    }
                }
                .accessibilityLabel("Área para testar a rolagem com o mouse")
            } footer: {
                Text("Os ajustes valem na hora.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { if !reduceMotion { run() } }
        .onChange(of: key) { schedule() }
    }

    private func box<Content: View, Footer: View>(title: String, @ViewBuilder content: () -> Content,
                                                  @ViewBuilder footer: () -> Footer) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            content()
                .frame(height: 130)
                .frame(maxWidth: .infinity)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.separator))
            footer().frame(height: 20)
        }
        .frame(maxWidth: .infinity)
    }

    /// Só o que muda o movimento dispara a prévia de novo.
    private var key: [Double] {
        [settings.animated ? 1 : 0, settings.fluidAttackMs, settings.fluidTailMs, settings.durationMs,
         settings.pixelsPerStep, settings.curve == .fluid ? 0 : (settings.curve == .linear ? 1 : 2)]
    }

    private func schedule() {
        pending?.cancel()
        guard !reduceMotion else { return }
        let work = DispatchWorkItem { run() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    private func run() {
        path = settings.trajectory(stepTimes: Self.stepTimes, durationMs: Self.total, stepMs: Self.stepMs)
        start = Date()
        playing = true
        // Sem isto o TimelineView redesenha para sempre e gasta CPU com a janela aberta.
        stopWork?.cancel()
        let work = DispatchWorkItem { playing = false }
        stopWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.total / 1000 + 0.1, execute: work)
    }

    private func offset(at date: Date) -> Double {
        guard !path.isEmpty else { return 0 }
        let ms = date.timeIntervalSince(start) * 1000
        guard ms >= 0 else { return 0 }
        let i = min(Int(ms / Self.stepMs), path.count - 1)
        return path[i]
    }
}
