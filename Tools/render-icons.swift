import AppKit
import CoreText
import ImageIO
import UniformTypeIdentifiers

// Renders Land of 10,000 Games icon artwork.
// usage: swift render.swift <outdir>

let outDir = URL(fileURLWithPath: CommandLine.arguments[1])
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

let navy = rgb(0x0A1A33), lake = rgb(0x13467A), shallow = rgb(0x1F6FA8)
let gold = rgb(0xF5C542), white = rgb(0xFFFFFF), foam = 0x8FD3FF as UInt32

// MARK: - Layers

func drawBack(_ ctx: CGContext, _ w: CGFloat, _ h: CGFloat) {
    let grad = CGGradient(colorsSpace: sRGB, colors: [navy, lake, shallow] as CFArray, locations: [0, 0.6, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: h), end: .zero, options: [])

    // Lake ripples along the bottom.
    let s = min(w, h)
    for i in 0..<3 {
        let y = h * 0.13 + CGFloat(i) * s * 0.06
        let wavelength = s * 0.24, amp = s * 0.016
        let path = CGMutablePath()
        var x = -wavelength * CGFloat(i) / 3
        path.move(to: CGPoint(x: x, y: y))
        while x < w {
            path.addQuadCurve(to: CGPoint(x: x + wavelength / 2, y: y), control: CGPoint(x: x + wavelength / 4, y: y + amp))
            path.addQuadCurve(to: CGPoint(x: x + wavelength, y: y), control: CGPoint(x: x + wavelength * 3 / 4, y: y - amp))
            x += wavelength
        }
        ctx.setStrokeColor(rgb(foam, 0.22 - CGFloat(i) * 0.06))
        ctx.setLineWidth(s * 0.014)
        ctx.setLineCap(.round)
        ctx.addPath(path)
        ctx.strokePath()
    }
}

func drawStar(_ ctx: CGContext, center c: CGPoint, radius r: CGFloat) {
    // Four-point "north star" sparkle.
    let inner = r * 0.28
    let path = CGMutablePath()
    for i in 0..<8 {
        let angle = CGFloat(i) * .pi / 4 + .pi / 2
        let len = i % 2 == 0 ? r : inner
        let p = CGPoint(x: c.x + cos(angle) * len, y: c.y + sin(angle) * len)
        i == 0 ? path.move(to: p) : path.addLine(to: p)
    }
    path.closeSubpath()
    ctx.setFillColor(gold)
    ctx.addPath(path)
    ctx.fillPath()
}

func font(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
    let base = NSFont.systemFont(ofSize: size, weight: weight)
    let rounded = base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor
    return NSFont(descriptor: rounded, size: size) ?? base
}

/// Draws a line of text centered at (cx, cy) using its visible glyph bounds.
func drawText(_ ctx: CGContext, _ text: String, font f: NSFont, color: CGColor, kern: CGFloat = 0, cx: CGFloat, cy: CGFloat) {
    let attrs: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: NSColor(cgColor: color)!, .kern: kern]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
    let b = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    ctx.textMatrix = .identity
    ctx.textPosition = CGPoint(x: cx - b.width / 2 - b.minX, y: cy - b.height / 2 - b.minY)
    CTLineDraw(line, ctx)
}

/// Star, "10K", "GAMES" — the icon's foreground.
func drawFront(_ ctx: CGContext, _ w: CGFloat, _ h: CGFloat) {
    let s = min(w, h)
    let cx = w / 2
    let main = s * 0.36
    let mainCY = h * 0.50
    drawStar(ctx, center: CGPoint(x: cx, y: mainCY + main * 0.62 + s * 0.08), radius: s * 0.075)
    drawText(ctx, "10K", font: font(main, .black), color: white, kern: -main * 0.02, cx: cx, cy: mainCY)
    drawText(ctx, "GAMES", font: font(s * 0.095, .heavy), color: gold, kern: s * 0.035, cx: cx, cy: mainCY - main * 0.5 - s * 0.085)
}

/// Wide Top Shelf banner: star + "LAND OF" / "10,000 GAMES".
func drawShelf(_ ctx: CGContext, _ w: CGFloat, _ h: CGFloat) {
    drawBack(ctx, w, h)
    let cx = w / 2
    drawStar(ctx, center: CGPoint(x: cx, y: h * 0.80), radius: h * 0.07)
    drawText(ctx, "LAND OF", font: font(h * 0.09, .heavy), color: gold, kern: h * 0.03, cx: cx, cy: h * 0.62)
    drawText(ctx, "10,000 GAMES", font: font(h * 0.24, .black), color: white, cx: cx, cy: h * 0.42)
}

// MARK: - Output

enum Kind { case back, front, full, shelf }

func render(_ kind: Kind, _ w: Int, _ h: Int, _ name: String) {
    let opaque = kind != .front
    let info = opaque ? CGImageAlphaInfo.noneSkipLast.rawValue : CGImageAlphaInfo.premultipliedLast.rawValue
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB, bitmapInfo: info)!
    ctx.setShouldAntialias(true)
    let W = CGFloat(w), H = CGFloat(h)
    switch kind {
    case .back: drawBack(ctx, W, H)
    case .front: drawFront(ctx, W, H)
    case .full: drawBack(ctx, W, H); drawFront(ctx, W, H)
    case .shelf: drawShelf(ctx, W, H)
    }
    let url = outDir.appendingPathComponent(name)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    print("wrote \(name) \(w)x\(h)")
}

// iPhone / iPad
render(.full, 1024, 1024, "ios-icon-1024.png")
// Apple TV home screen icon (layered)
render(.back, 400, 240, "tv-back.png");    render(.back, 800, 480, "tv-back@2x.png")
render(.front, 400, 240, "tv-front.png");  render(.front, 800, 480, "tv-front@2x.png")
// Apple TV App Store icon (layered)
render(.back, 1280, 768, "tv-store-back.png")
render(.front, 1280, 768, "tv-store-front.png")
// Top Shelf banners
render(.shelf, 1920, 720, "shelf.png");       render(.shelf, 3840, 1440, "shelf@2x.png")
render(.shelf, 2320, 720, "shelf-wide.png");  render(.shelf, 4640, 1440, "shelf-wide@2x.png")
// Preview of the TV icon with both layers
render(.full, 800, 480, "preview-tv.png")
