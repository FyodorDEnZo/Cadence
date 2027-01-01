import AppKit
import SwiftUI

// MARK: - Visuals from current lyric edits

/// Dream Blur, Camcorder, Film Roll, Halftone and Cut Paper: all made from the song's own artwork and colours.

private func frac(_ x: Double) -> Double { x - floor(x) }

extension VisualScene {
    private var colours: [Color] { NowPlaying.shared.palette.map { Color(nsColor: $0) } }
    private var calm: Bool { CalmMotion.shared.on }

    private func cover(_ size: CGSize, _ image: NSImage) -> some View {
        Image(nsImage: image).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
            .frame(width: size.width, height: size.height)
    }

    // MARK: Dream Blur

    /// The cover out of focus, two layers drifting against each other, with soft lights floating up.
    var dreamBlur: some View {
        let soft = NowPlaying.shared.backdrop ?? art
        let drift = t * 0.05 * speed
        return ZStack {
            LinearGradient(colors: colours.map { $0.opacity(0.8) }, startPoint: .topLeading, endPoint: .bottomTrailing)
            cover(size, soft).scaleEffect(1.45 + 0.05 * sin(drift * 1.3)).rotationEffect(.degrees(sin(drift) * 6))
            cover(size, soft).scaleEffect(x: -1.7, y: 1.7).offset(x: cos(drift * 0.8) * size.width * 0.06)
                .rotationEffect(.degrees(cos(drift * 0.7) * 8)).opacity(0.45).blendMode(.softLight)
            Canvas { ctx, size in
                ctx.blendMode = .plusLighter
                let big = max(size.width, size.height)
                for i in 0..<16 {
                    let rise = frac(noise(i, 502) + t * (0.004 + 0.006 * noise(i, 503)) * speed)
                    let x = size.width * (noise(i, 501) + 0.03 * sin(t * 0.2 + Double(i)))
                    let y = size.height * (1.1 - 1.2 * rise)
                    // Fades at both ends of its climb, so no light pops in or out.
                    let strength = sin(rise * .pi) * (0.1 + 0.1 * noise(i, 504)) * (1 + 0.35 * min(kick, 1))
                    soft_(&ctx, CGPoint(x: x, y: y), big * (0.03 + 0.06 * noise(i, 505)),
                          (i % 3 == 0 ? Color.white : colours[i % colours.count]).opacity(strength))
                }
            }
        }
    }

    private func soft_(_ ctx: inout GraphicsContext, _ center: CGPoint, _ radius: Double, _ color: Color) {
        self.soft(&ctx, center, radius, color)
    }

    // MARK: Camcorder

    /// The cover as if filmed on a tape camera: hand shake, washed colour, scan lines and the viewfinder text.
    var camcorder: some View {
        let sway = calm ? 0 : motion
        let unit = min(size.width, size.height)
        let seconds = Int(t) % 3600
        let zoom: Double = 1.14 + sway * (0.03 * sin(t * 0.13) + 0.02 * kick)
        let dx: Double = sway * unit * 0.006 * (sin(t * 0.9) + 0.5 * sin(t * 2.3))
        let dy: Double = sway * unit * 0.006 * (cos(t * 0.7) + 0.5 * sin(t * 1.9))
        return ZStack {
            cover(size, art)
                .scaleEffect(zoom)
                .offset(x: dx, y: dy)
                .saturation(0.8)
                .contrast(0.9)
            hexColor(0x3A6B8C, 0.16).blendMode(.plusLighter)
            Canvas { ctx, size in
                var lines = Path()
                let gap = max(3, size.height / 240)
                for y in stride(from: 0, to: size.height, by: gap) {
                    lines.addRect(CGRect(x: 0, y: y, width: size.width, height: gap * 0.4))
                }
                ctx.fill(lines, with: .color(.black.opacity(0.16)))
                guard !calm else { return }
                // A band of tape noise rolling slowly up.
                let band = size.height * (1.1 - 1.2 * frac(t * 0.05))
                for k in 0..<26 {
                    let y = band + (noise(k &+ Int(t * 12) &* 31, 511) - 0.5) * size.height * 0.05
                    let x = noise(k &+ Int(t * 12) &* 17, 512) * size.width
                    ctx.fill(Path(CGRect(x: x, y: y, width: size.width * 0.12 * noise(k, 513), height: max(1, gap * 0.5))),
                             with: .color(.white.opacity(0.22)))
                }
            }
            VStack {
                HStack {
                    HStack(spacing: unit * 0.014) {
                        Circle().fill(Color.red).frame(width: unit * 0.02, height: unit * 0.02)
                            .opacity(calm || frac(t * 0.5) < 0.6 ? 1 : 0.15)
                        Text("REC")
                    }
                    Spacer()
                    Text(String(format: "0:%02d:%02d", seconds / 60, seconds % 60)).monospacedDigit()
                }
                Spacer()
                HStack {
                    // Cards and clips have the song or the Cadence mark down here.
                    if !clip { Text(Self.stamp).monospacedDigit() }
                    Spacer()
                    if !clip { Text("SP") }
                }
            }
            .font(.system(size: unit * 0.032, weight: .bold, design: .monospaced))
            .foregroundStyle(Color.white.opacity(0.9))
            .shadow(color: .black.opacity(0.6), radius: 2, x: 1, y: 1)
            .padding(.horizontal, size.width * 0.05)
            .padding(.vertical, size.height * 0.06)
        }
    }

    private static var stamp: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d yyyy"
        return formatter.string(from: Date()).uppercased()
    }

    // MARK: Film Roll

    /// Frames of the cover on a strip of film sliding past at a slant, over its own warm blur.
    var filmRoll: some View {
        let soft = NowPlaying.shared.backdrop ?? art
        return ZStack {
            cover(size, soft).scaleEffect(1.3)
            hexColor(0x2A1206, 0.45)
            Canvas { ctx, size in
                let image = ctx.resolve(Image(nsImage: art))
                let h = size.height * 0.5, frame = h * 1.18, gap = h * 0.07, step = frame + gap
                ctx.translateBy(x: size.width / 2, y: size.height / 2)
                ctx.rotate(by: .degrees(-7))
                let reach = max(size.width, size.height) * 0.85
                let strip = CGRect(x: -reach, y: -h * 0.66, width: reach * 2, height: h * 1.32)
                ctx.fill(Path(strip), with: .color(hexColor(0x0D0907)))
                let slide = frac(t * 0.045 * speed) * step
                let count = Int(reach / step) + 2
                for i in -count...count {
                    let box = CGRect(x: Double(i) * step - slide - frame / 2, y: -h / 2, width: frame, height: h)
                    guard box.maxX > -reach, box.minX < reach else { continue }
                    var layer = ctx
                    layer.clip(to: Path(roundedRect: box, cornerRadius: h * 0.03))
                    let ratio = image.size.width / max(image.size.height, 1)
                    let fill = ratio > frame / h ? CGSize(width: h * ratio, height: h) : CGSize(width: frame, height: frame / max(ratio, 0.01))
                    layer.draw(image, in: CGRect(x: box.midX - fill.width / 2, y: box.midY - fill.height / 2,
                                                 width: fill.width, height: fill.height))
                    layer.fill(Path(box), with: .color(hexColor(0xFF9A4A, 0.14 + 0.08 * min(kick, 1))))
                }
                // Sprocket holes run with the film.
                let hole = h * 0.085
                var holes = Path()
                let pitch = step / 7
                for i in -(count * 7)...(count * 7) {
                    let x = Double(i) * pitch - slide
                    for y in [-h * 0.62, h * 0.62 - hole * 0.75] {
                        holes.addRoundedRect(in: CGRect(x: x, y: y, width: hole, height: hole * 0.75),
                                             cornerSize: CGSize(width: hole * 0.2, height: hole * 0.2))
                    }
                }
                ctx.fill(holes, with: .color(hexColor(0xE9D9BE, 0.75)))
            }
            // A warm leak that swells with the music.
            RadialGradient(colors: [hexColor(0xFF7A2E, 0.4 + 0.15 * min(kick, 1)), .clear], center: .topTrailing,
                           startRadius: 0, endRadius: size.width * 0.6)
                .blendMode(.screen)
        }
    }

    // MARK: Halftone

    /// The cover printed in dots: bigger where it's brighter, breathing with the beat.
    func halftone(_ ctx: inout GraphicsContext, _ size: CGSize) {
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(hexColor(0x0E0C14)))
        let luma = Luma.of(art)
        let rows = 46
        let cell = size.height / Double(rows)
        let columns = Int(size.width / cell) + 2
        let side = max(size.width, size.height)  // the square cover fills the screen
        let wave = t * 0.5 * speed
        var first = Path(), second = Path()
        for row in 0...rows {
            for column in 0..<columns {
                let x = (Double(column) + (row % 2 == 0 ? 0 : 0.5)) * cell, y = Double(row) * cell
                let u = (x - size.width / 2) / side + 0.5, v = (y - size.height / 2) / side + 0.5
                let light = luma[u, v]
                let swell = 1 + 0.1 * sin(wave + u * 7 + v * 5) + 0.22 * min(kick, 1) * light
                let r = cell * 0.68 * light.squareRoot() * swell
                guard r > cell * 0.08 else { continue }
                let dot = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                first.addEllipse(in: dot)
                if light > 0.35 { second.addEllipse(in: dot.insetBy(dx: r * 0.3, dy: r * 0.3).offsetBy(dx: cell * 0.12, dy: cell * 0.12)) }
            }
        }
        ctx.fill(first, with: .linearGradient(Gradient(colors: colours), startPoint: .zero,
                                              endPoint: CGPoint(x: size.width, y: size.height)))
        ctx.blendMode = .plusLighter
        ctx.fill(second, with: .color(colours[1 % colours.count].opacity(0.3)))
        ctx.blendMode = .normal
        shadeTop(&ctx, size)
    }

    // MARK: Cut Paper

    /// A scrapbook page: kraft paper, torn pieces of the cover, tape, dots and pen stars.
    func cutPaper(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let w = size.width, h = size.height, unit = min(w, h)
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(hexColor(0xCDB898)))
        // Paper fibres.
        for i in 0..<140 {
            let x = noise(i, 521) * w, y = noise(i, 522) * h
            var fibre = Path()
            fibre.move(to: CGPoint(x: x, y: y))
            fibre.addLine(to: CGPoint(x: x + unit * 0.03 * (noise(i, 523) - 0.5), y: y + unit * 0.012))
            ctx.stroke(fibre, with: .color(hexColor(i % 2 == 0 ? 0xA88F6A : 0xE6D6BB, 0.5)), lineWidth: 1)
        }
        // Blocks of coloured paper from the album.
        let blocks: [(Double, Double, Double, Double, Color)] = [
            (0.16, 0.3, 0.42, 0.6, colours[0]), (0.86, 0.72, 0.5, 0.52, colours[1 % colours.count]),
            (0.62, 0.12, 0.5, 0.24, hexColor(0xF4EFE2)), (0.3, 0.92, 0.6, 0.26, hexColor(0x17140F)),
        ]
        for (i, b) in blocks.enumerated() { scrap(&ctx, CGPoint(x: b.0 * w, y: b.1 * h), CGSize(width: b.2 * unit, height: b.3 * unit), 40 + i, .color(b.4)) }
        // Torn pieces of the cover.
        let image = ctx.resolve(Image(nsImage: art))
        for (i, p) in [(0.14, 0.62, 0.5), (0.85, 0.3, 0.56), (0.52, 0.96, 0.36)].enumerated() {
            let center = CGPoint(x: p.0 * w, y: p.1 * h), side = p.2 * unit
            scrap(&ctx, center, CGSize(width: side * 1.05, height: side * 1.05), 60 + i, .color(hexColor(0xFBF7EC)))
            scrap(&ctx, center, CGSize(width: side * 0.96, height: side * 0.96), 60 + i, .image(image))
            // Tape across the top.
            var layer = ctx
            layer.translateBy(x: center.x, y: center.y - side * 0.5)
            layer.rotate(by: .degrees((noise(i, 524) - 0.5) * 40))
            layer.fill(Path(CGRect(x: -side * 0.16, y: -side * 0.045, width: side * 0.32, height: side * 0.09)),
                       with: .color(hexColor(0xFFF1C2, 0.72)))
        }
        // Print dots in a corner, and pen stars that redraw a few times a second.
        for row in 0..<9 {
            for column in 0..<9 - row {
                let r = unit * 0.008 * (1 - Double(row + column) / 12)
                ctx.fill(Path(ellipseIn: CGRect(x: w - unit * 0.035 * Double(column + 1), y: unit * 0.035 * Double(row + 1), width: r * 2, height: r * 2)),
                         with: .color(hexColor(0xE2482D, 0.8)))
            }
        }
        let frame = calm ? 0 : Int(t * 5)
        for i in 0..<7 {
            let center = CGPoint(x: w * (0.08 + 0.86 * noise(i, 525)), y: h * (0.08 + 0.84 * noise(i, 526)))
            let r = unit * (0.02 + 0.018 * noise(i, 527)) * (1 + 0.3 * min(kick, 1))
            var star = Path()
            for k in 0..<4 {
                let a = Double(k) * .pi / 4 + (noise(i &* 11 &+ k &+ frame % 3, 528) - 0.5) * 0.25
                star.move(to: CGPoint(x: center.x - cos(a) * r, y: center.y - sin(a) * r))
                star.addLine(to: CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r))
            }
            ctx.stroke(star, with: .color(hexColor(0x17140F, 0.85)), style: StrokeStyle(lineWidth: max(1.5, unit * 0.004), lineCap: .round))
        }
        shadeTop(&ctx, size)
    }

    /// Shade along the top of a pale scene, so the clock there can be read.
    private func shadeTop(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let area = CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.34)
        ctx.fill(Path(area), with: .linearGradient(Gradient(colors: [.black.opacity(0.6), .black.opacity(0.4), .clear]),
                                                   startPoint: .zero, endPoint: CGPoint(x: 0, y: area.height)))
    }

    private enum Fill { case color(Color), image(GraphicsContext.ResolvedImage) }

    private func scrap(_ ctx: inout GraphicsContext, _ center: CGPoint, _ size: CGSize, _ seed: Int, _ fill: Fill) {
        var layer = ctx
        layer.translateBy(x: center.x, y: center.y)
        // Lifts a hair with the music, as if the page were breathing.
        layer.rotate(by: .degrees((noise(seed, 531) - 0.5) * 22 + sin(t * 0.4 + Double(seed)) * 0.7 * motion))
        let rect = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        let shape = TornPaper(seed: seed).path(in: rect)
        switch fill {
        case .color(let color):
            layer.addFilter(.shadow(color: .black.opacity(0.35), radius: 7, y: 4))
            layer.fill(shape, with: .color(color))
        case .image(let image):
            layer.clip(to: shape)
            let side = max(size.width, size.height), ratio = image.size.width / max(image.size.height, 1)
            let w = side * max(ratio, 1), h = side * max(1 / max(ratio, 0.01), 1)
            layer.draw(image, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
        }
    }
}

/// How bright the artwork is across a small grid, worked out once per cover for the halftone.
final class Luma {
    private static var last: (image: ObjectIdentifier, luma: Luma)?
    private static let side = 72
    private let values: [Double]

    static func of(_ image: NSImage) -> Luma {
        if let last, last.image == ObjectIdentifier(image) { return last.luma }
        let made = Luma(image)
        last = (ObjectIdentifier(image), made)
        return made
    }

    init(_ image: NSImage) {
        let n = Self.side
        var pixels = [UInt8](repeating: 0, count: n * n)
        let drawn: Bool = pixels.withUnsafeMutableBytes { raw in
            guard let context = CGContext(data: raw.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
                  let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return false }
            context.interpolationQuality = .medium
            // Fill the square with the middle of the picture, like the other scenes do.
            let w = Double(cg.width), h = Double(cg.height), scale = Double(n) / max(min(w, h), 1)
            context.draw(cg, in: CGRect(x: (Double(n) - w * scale) / 2, y: (Double(n) - h * scale) / 2, width: w * scale, height: h * scale))
            return true
        }
        let sorted = pixels.sorted()
        // Stretched to the cover's own darkest and lightest, so a dim cover still prints.
        let low = Double(sorted[sorted.count / 20]), high = Double(sorted[sorted.count * 19 / 20])
        guard drawn, high - low > 8 else {
            // Nothing to print (no cover, or a flat one): gentle waves instead.
            values = (0..<n * n).map { i -> Double in
                let x = Double(i % n), y = Double(i / n)
                return 0.35 + 0.3 * sin(x * 0.15) * cos(y * 0.12)
            }
            return
        }
        values = pixels.map { p -> Double in min(max((Double(p) - low) / (high - low), 0), 1) }
    }

    /// Brightness 0…1 at a point of the square, both 0…1 from the top left.
    subscript(_ u: Double, _ v: Double) -> Double {
        let n = Self.side
        let x = min(max(Int(u * Double(n)), 0), n - 1), y = min(max(Int(v * Double(n)), 0), n - 1)
        return values[y * n + x]
    }
}
