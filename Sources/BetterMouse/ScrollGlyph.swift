import CoreGraphics

/// Símbolo do BetterMouse (opção D, escolhida pelo Marco em 27/11): setas para cima e para baixo,
/// haste no meio e marcas leves dos lados. Desenhado numa grade de 24×24 com o eixo y para baixo.
/// Usado pelo ícone da barra de menus e pelo script do ícone do app (scripts/make-icon.swift).
enum ScrollGlyph {
    struct Stroke {
        let path: CGPath
        let width: CGFloat   // na grade de 24
        let alpha: CGFloat
    }

    /// Calculado a cada desenho (só acontece ao criar o ícone): evita estado global com CGPath.
    static var strokes: [Stroke] {
        func p(_ pts: [(CGFloat, CGFloat)]) -> CGPath {
            let m = CGMutablePath()
            m.move(to: CGPoint(x: pts[0].0, y: pts[0].1))
            for q in pts.dropFirst() { m.addLine(to: CGPoint(x: q.0, y: q.1)) }
            return m
        }
        let ticks = CGMutablePath()
        ticks.move(to: CGPoint(x: 5, y: 12)); ticks.addLine(to: CGPoint(x: 6.4, y: 12))
        ticks.move(to: CGPoint(x: 17.6, y: 12)); ticks.addLine(to: CGPoint(x: 19, y: 12))
        return [
            Stroke(path: p([(8, 8.5), (12, 4.5), (16, 8.5)]), width: 1.9, alpha: 1),
            Stroke(path: p([(8, 15.5), (12, 19.5), (16, 15.5)]), width: 1.9, alpha: 1),
            Stroke(path: p([(12, 9.5), (12, 14.5)]), width: 1.9, alpha: 0.9),
            Stroke(path: ticks, width: 1.7, alpha: 0.45),
        ]
    }

    /// Desenha o símbolo em `rect` (contexto com y para baixo), na cor `color`.
    static func draw(in ctx: CGContext, rect: CGRect, color: CGColor) {
        let s = min(rect.width, rect.height) / 24
        ctx.saveGState()
        ctx.translateBy(x: rect.midX - 12 * s, y: rect.midY - 12 * s)
        ctx.scaleBy(x: s, y: s)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        for st in strokes {
            ctx.setStrokeColor(color.copy(alpha: color.alpha * st.alpha) ?? color)
            ctx.setLineWidth(st.width)
            ctx.addPath(st.path)
            ctx.strokePath()
        }
        ctx.restoreGState()
    }
}
