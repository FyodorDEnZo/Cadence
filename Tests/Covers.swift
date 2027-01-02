import SwiftUI

/// Made-up album covers for the previews: four small scenes, so a page of looks isn't all one song.
struct Cover: View {
    let kind: Int

    var body: some View {
        Canvas { ctx, size in
            let s = size.width
            switch kind % 4 {
            case 0: lanterns(&ctx, s)
            case 1: tide(&ctx, s)
            case 2: arches(&ctx, s)
            default: garden(&ctx, s)
            }
            grain(&ctx, s)
        }
        .frame(width: 640, height: 640)
    }

    private func c(_ hex: String, _ opacity: Double = 1) -> Color { Color(hex: hex).opacity(opacity) }

    private func ground(_ ctx: inout GraphicsContext, _ s: CGFloat, _ stops: [(String, Double)]) {
        let gradient = Gradient(stops: stops.map { .init(color: c($0.0), location: $0.1) })
        ctx.fill(Path(CGRect(x: 0, y: 0, width: s, height: s)), with: .linearGradient(gradient, startPoint: .zero, endPoint: CGPoint(x: 0, y: s)))
    }

    private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }

    private func glow(_ ctx: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        ctx.fill(circle(x, y, r), with: .radialGradient(Gradient(colors: [color, color.opacity(0)]), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
    }

    /// A ridge across the cover: two slow waves added together.
    private func ridge(_ s: CGFloat, _ y: CGFloat, _ height: CGFloat, _ a: Double, _ b: Double, _ phase: Double) -> Path {
        Path { p in
            p.move(to: CGPoint(x: 0, y: s))
            for x in stride(from: 0, through: s, by: 4) {
                let t = Double(x / s)
                p.addLine(to: CGPoint(x: x, y: y - height * CGFloat(sin(t * a + phase) * 0.6 + sin(t * b + phase * 2.3) * 0.4)))
            }
            p.addLine(to: CGPoint(x: s, y: s))
        }
    }

    /// Paper lanterns rising over a river.
    private func lanterns(_ ctx: inout GraphicsContext, _ s: CGFloat) {
        ground(&ctx, s, [("#1B1145", 0), ("#6A2C85", 0.34), ("#F0607A", 0.58), ("#FFB36B", 0.7), ("#2A1550", 0.71), ("#140B2E", 1)])
        glow(&ctx, s * 0.68, s * 0.34, s * 0.42, c("#FFD9A0", 0.55))
        ctx.fill(circle(s * 0.68, s * 0.34, s * 0.15), with: .linearGradient(Gradient(colors: [c("#FFF6DC"), c("#FFC98A")]), startPoint: CGPoint(x: 0, y: s * 0.19), endPoint: CGPoint(x: 0, y: s * 0.5)))
        ctx.fill(Path { $0.addPath(ridge(s, s * 0.6, s * 0.05, 7, 13, 0.4)) }, with: .color(c("#8A3A7E")))
        ctx.fill(ridge(s, s * 0.665, s * 0.04, 5, 17, 2.1), with: .color(c("#4B1F66")))
        ctx.fill(Path(CGRect(x: 0, y: s * 0.7, width: s, height: s * 0.3)), with: .linearGradient(Gradient(colors: [c("#C5506F"), c("#3A1A5A"), c("#140B2E")]), startPoint: CGPoint(x: 0, y: s * 0.7), endPoint: CGPoint(x: 0, y: s)))
        for i in 0..<9 {  // the moon's light, broken up on the water
            let y = s * (0.715 + Double(i) * 0.028), w = s * (0.27 - Double(i) * 0.014)
            ctx.fill(Path(roundedRect: CGRect(x: s * 0.68 - w / 2 + CGFloat(sin(Double(i) * 2.2)) * 9, y: y, width: w, height: 5), cornerRadius: 3), with: .color(c("#FFE0AE", 0.75 - Double(i) * 0.07)))
        }
        for (x, y, k) in [(0.2, 0.3, 1.25), (0.38, 0.14, 0.75), (0.42, 0.45, 0.6), (0.1, 0.56, 0.5), (0.87, 0.13, 0.55), (0.56, 0.55, 0.38)] as [(Double, Double, Double)] {
            let w = s * 0.085 * k, h = w * 1.25, px = s * x, py = s * y
            glow(&ctx, px, py, w * 2.6, c("#FFA53D", 0.5))
            let body = Path { p in
                p.move(to: CGPoint(x: px - w * 0.36, y: py + h * 0.5))
                p.addCurve(to: CGPoint(x: px, y: py - h * 0.55), control1: CGPoint(x: px - w * 0.72, y: py - h * 0.1), control2: CGPoint(x: px - w * 0.5, y: py - h * 0.55))
                p.addCurve(to: CGPoint(x: px + w * 0.36, y: py + h * 0.5), control1: CGPoint(x: px + w * 0.5, y: py - h * 0.55), control2: CGPoint(x: px + w * 0.72, y: py - h * 0.1))
                p.closeSubpath()
            }
            ctx.fill(body, with: .linearGradient(Gradient(colors: [c("#E8512F"), c("#FF9A3C"), c("#FFF0B8")]), startPoint: CGPoint(x: px, y: py - h * 0.55), endPoint: CGPoint(x: px, y: py + h * 0.5)))
        }
    }

    /// A low sun over banded sea, with one sail.
    private func tide(_ ctx: inout GraphicsContext, _ s: CGFloat) {
        ground(&ctx, s, [("#0E4C8F", 0), ("#2E9FD0", 0.4), ("#BDEBE4", 0.62), ("#0D5E8C", 0.63), ("#06264F", 1)])
        glow(&ctx, s * 0.36, s * 0.5, s * 0.48, c("#FFF3C9", 0.6))
        var sky = ctx
        sky.clip(to: Path(CGRect(x: 0, y: 0, width: s, height: s * 0.63)))
        sky.fill(circle(s * 0.36, s * 0.52, s * 0.21), with: .linearGradient(Gradient(colors: [c("#FFFBEA"), c("#FFD66B")]), startPoint: CGPoint(x: 0, y: s * 0.3), endPoint: CGPoint(x: 0, y: s * 0.7)))
        for (i, hex) in ["#3FA7C4", "#1F82AF", "#0F6496", "#0A4A7C", "#073563", "#04234B"].enumerated() {
            let y = s * (0.645 + Double(i) * 0.062)
            ctx.fill(ridge(s, y, s * (0.008 + Double(i) * 0.004), 16 - Double(i) * 1.6, 29 - Double(i) * 3, Double(i) * 1.7), with: .color(c(hex)))
        }
        let x = s * 0.7, y = s * 0.645
        ctx.fill(Path { $0.move(to: CGPoint(x: x, y: y - s * 0.26)); $0.addQuadCurve(to: CGPoint(x: x + s * 0.115, y: y), control: CGPoint(x: x + s * 0.1, y: y - s * 0.12)); $0.addLine(to: CGPoint(x: x, y: y)) }, with: .color(c("#FFF9EE")))
        ctx.fill(Path { $0.move(to: CGPoint(x: x - 6, y: y - s * 0.21)); $0.addQuadCurve(to: CGPoint(x: x - s * 0.08, y: y), control: CGPoint(x: x - s * 0.06, y: y - s * 0.09)); $0.addLine(to: CGPoint(x: x - 6, y: y)) }, with: .color(c("#FF6B4A")))
        ctx.fill(Path { $0.move(to: CGPoint(x: x - s * 0.1, y: y + 7)); $0.addLine(to: CGPoint(x: x + s * 0.135, y: y + 7)); $0.addQuadCurve(to: CGPoint(x: x - s * 0.06, y: y + s * 0.045), control: CGPoint(x: x + s * 0.08, y: y + s * 0.05)) }, with: .color(c("#07264A")))
    }

    /// Nested doorways with a ball of light at the far end.
    private func arches(_ ctx: inout GraphicsContext, _ s: CGFloat) {
        ground(&ctx, s, [("#FF9FB2", 0), ("#F2708F", 1)])
        let tones = [("#FFC2C7", "#E9577E"), ("#F98BA0", "#C93A6B"), ("#E45C84", "#9C2459"), ("#B8376B", "#6B1647")]
        for (i, tone) in tones.enumerated() {
            let w = s * (0.86 - Double(i) * 0.185), x = s * 0.5 - w / 2 + s * 0.02 * Double(i), top = s * (0.1 + Double(i) * 0.105)
            let arch = Path { p in
                p.move(to: CGPoint(x: x, y: s)); p.addLine(to: CGPoint(x: x, y: top + w / 2))
                p.addArc(center: CGPoint(x: x + w / 2, y: top + w / 2), radius: w / 2, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                p.addLine(to: CGPoint(x: x + w, y: s))
            }
            ctx.fill(arch, with: .linearGradient(Gradient(colors: [c(tone.0), c(tone.1)]), startPoint: CGPoint(x: x, y: top), endPoint: CGPoint(x: x + w, y: s)))
        }
        glow(&ctx, s * 0.56, s * 0.66, s * 0.3, c("#FFE9B8", 0.8))
        ctx.fill(circle(s * 0.56, s * 0.66, s * 0.085), with: .linearGradient(Gradient(colors: [c("#FFFDF2"), c("#FFC76E")]), startPoint: CGPoint(x: 0, y: s * 0.57), endPoint: CGPoint(x: 0, y: s * 0.75)))
        for i in 0..<6 {  // steps towards it
            let k = Double(i) / 5, w = s * (0.3 + k * 0.62), y = s * (0.8 + k * k * 0.17)
            ctx.fill(Path(CGRect(x: s * 0.55 - w / 2, y: y, width: w, height: s * (0.02 + k * 0.05))), with: .linearGradient(Gradient(colors: [c("#FFD9C4"), c("#E2557E")]), startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: 0, y: y + s * 0.06)))
        }
    }

    /// Big leaves around a yellow moon.
    private func garden(_ ctx: inout GraphicsContext, _ s: CGFloat) {
        ground(&ctx, s, [("#0B3B3C", 0), ("#137A5F", 0.65), ("#0A2E35", 1)])
        glow(&ctx, s * 0.55, s * 0.4, s * 0.5, c("#E9F58E", 0.45))
        ctx.fill(circle(s * 0.55, s * 0.4, s * 0.19), with: .linearGradient(Gradient(colors: [c("#FFFBD0"), c("#F2D34E")]), startPoint: CGPoint(x: 0, y: s * 0.2), endPoint: CGPoint(x: 0, y: s * 0.6)))
        func leaf(_ x: Double, _ y: Double, _ length: Double, _ angle: Double, _ light: String, _ dark: String) {
            var turned = ctx
            turned.translateBy(x: s * x, y: s * y)
            turned.rotate(by: .degrees(angle))
            let l = s * length, w = l * 0.3
            func half(_ side: CGFloat) -> Path { Path { $0.move(to: .zero); $0.addCurve(to: CGPoint(x: 0, y: -l), control1: CGPoint(x: side * w, y: -l * 0.25), control2: CGPoint(x: side * w * 0.9, y: -l * 0.75)); $0.closeSubpath() } }
            turned.fill(half(-1), with: .color(c(light)))
            turned.fill(half(1), with: .color(c(dark)))
            for k in 1..<7 {
                let y = -l * Double(k) / 7.5
                turned.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: -w * 0.5, y: y - l * 0.09)); $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: w * 0.5, y: y - l * 0.09)) }, with: .color(c("#06292C", 0.35)), lineWidth: 2)
            }
        }
        leaf(0.05, 0.9, 0.75, 14, "#1E9B72", "#0F6B57"); leaf(0.98, 0.95, 0.8, -24, "#168A6C", "#0B5A4E")
        leaf(-0.02, 0.5, 0.5, 62, "#0F6653", "#0A4A45"); leaf(1.03, 0.42, 0.48, -70, "#117058", "#094A44")
        leaf(0.28, 1.04, 0.62, -8, "#3FC48A", "#1B8C6A"); leaf(0.72, 1.06, 0.66, 10, "#35B780", "#157D60")
        leaf(0.5, 1.08, 0.5, 2, "#8BE07E", "#3FAE70")
        leaf(0.12, 1.1, 0.5, 30, "#F2724E", "#C2452F"); leaf(0.9, 1.1, 0.46, -32, "#F28B5A", "#C9502F")
    }

    /// A print's fine speckle, the same on every drawing.
    private func grain(_ ctx: inout GraphicsContext, _ s: CGFloat) {
        var seed: UInt64 = 7
        func next() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
        for _ in 0..<9000 {
            let rect = CGRect(x: next() * s, y: next() * s, width: 1.3, height: 1.3)
            ctx.fill(Path(rect), with: .color(next() > 0.5 ? .white.opacity(0.07) : .black.opacity(0.09)))
        }
    }
}
