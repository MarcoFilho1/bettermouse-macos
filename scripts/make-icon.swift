// Gera Resources/AppIcon.icns com o símbolo de Sources/BetterMouse/ScrollGlyph.swift.
// Uso: scripts/make-icon.sh
import AppKit

func render(_ size: Int) -> Data {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let S = CGFloat(size)
    // Grade de ícone do macOS: fundo de 824/1024 centrado, cantos de 185/1024.
    let inset = S * 100 / 1024
    let box = CGRect(x: inset, y: inset, width: S - 2 * inset, height: S - 2 * inset)
    let shape = CGPath(roundedRect: box, cornerWidth: S * 185 / 1024, cornerHeight: S * 185 / 1024, transform: nil)
    // Sombra leve embaixo.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -S * 10 / 1024), blur: S * 24 / 1024,
                  color: CGColor(gray: 0, alpha: 0.28))
    ctx.addPath(shape); ctx.setFillColor(CGColor(red: 0.08, green: 0.6, blue: 0.43, alpha: 1)); ctx.fillPath()
    ctx.restoreGState()
    // Degradê verde de cima (#3CCF9A) para baixo (#139A6D). O contexto tem y para cima.
    ctx.saveGState()
    ctx.addPath(shape); ctx.clip()
    let grad = CGGradient(colorsSpace: cs, colors: [
        CGColor(red: 0x3c/255, green: 0xcf/255, blue: 0x9a/255, alpha: 1),
        CGColor(red: 0x13/255, green: 0x9a/255, blue: 0x6d/255, alpha: 1)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: box.maxY), end: CGPoint(x: 0, y: box.minY), options: [])
    ctx.restoreGState()
    // Símbolo branco ocupando ~46% do fundo (a grade de 24 tem margem) (y para baixo, como a grade do símbolo).
    ctx.translateBy(x: 0, y: S); ctx.scaleBy(x: 1, y: -1)
    let g = box.width * 0.74
    ScrollGlyph.draw(in: ctx, rect: CGRect(x: S / 2 - g / 2, y: S / 2 - g / 2, width: g, height: g),
                     color: CGColor(gray: 1, alpha: 1))
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try! render(base).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base).png"))
    try! render(base * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base)@2x.png"))
}
