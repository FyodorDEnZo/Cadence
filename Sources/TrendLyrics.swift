import AppKit
import SwiftUI

// MARK: - Lyric styles from current lyric edits

/// Soft Blur, Afterglow, Editorial, Scribble and Collage. Unlike the one-word styles these set the whole line, and
/// the last line leaves while the next arrives, so nothing ever snaps on or off.

private func clamp01(_ x: Double) -> Double { min(max(x, 0), 1) }

/// Eases in and out with no sudden start or stop, unlike a plain ease-out.
private func smoother(_ x: Double) -> Double {
    let x = clamp01(x)
    return x * x * x * (x * (x * 6 - 15) + 10)
}

/// Comes to rest like a soft spring: a little past the mark, then back.
private func settle(_ x: Double) -> Double {
    let x = max(x, 0)
    return 1 - exp(-6 * x) * cos(7 * x)
}

enum TrendLyrics {
    static let kinds: [(tag: String, name: String)] = [
        ("softblur", "Soft Blur — words melt in and out of focus"),
        ("afterglow", "Afterglow — light passes through the line"),
        ("editorial", "Editorial — clean type, one word in big italics"),
        ("scribble", "Scribble — handwritten, with pen marks"),
        ("collage", "Collage — words cut out of paper"),
    ]

    /// How long a line takes to leave once the next one starts.
    static let exit = 0.36

    /// Shrinks the type so a long line still fits in about `rows` rows.
    static func fit(_ characters: Int, size: Double, width: Double, rows: Double = 3) -> Double {
        guard characters > 0, size > 0 else { return size }
        let perRow = width / (size * 0.62)
        let needed = Double(characters) / max(perRow, 1)
        return needed <= rows ? size : size * max(0.4, (rows / needed).squareRoot())
    }

    /// Black or white, whichever reads better on this colour.
    static func ink(on paper: NSColor) -> Color {
        guard let c = paper.usingColorSpace(.sRGB) else { return .white }
        let light = 0.299 * c.redComponent + 0.587 * c.greenComponent + 0.114 * c.blueComponent
        return light > 0.6 ? hexColor(0x17140F) : .white
    }

    /// The word a line leans on: its longest, or the later of two the same length. Short words never qualify.
    static func key(_ words: [String]) -> Int? {
        let lengths = words.map { $0.filter(\.isLetter).count }
        guard words.count > 1, let most = lengths.max(), most >= 4 else { return nil }
        return lengths.lastIndex(of: most)
    }
}

private extension View {
    /// How a line goes: lifting, blurring and fading quickly enough that it never tangles with the next one.
    func leaving(_ out: Double, _ size: Double) -> some View {
        blur(radius: out * size * 0.16)
            .opacity((1 - out) * (1 - out))
            .offset(y: -out * size * 0.7)
    }
}

extension KineticLyricsView {
    @ViewBuilder
    func trend(_ m: Moment) -> some View {
        let now = m.words[m.index].start + m.age
        let since = now - m.words[m.line.lowerBound].start
        ZStack {
            if since < TrendLyrics.exit, let last = previousLine(m) {
                line(m, last, now: now, leaving: clamp01(since / TrendLyrics.exit))
            }
            line(m, m.line, now: now, leaving: 0)
        }
        .frame(maxWidth: m.size.width * 0.86)
    }

    /// The line before, if it was still being sung just before this one.
    private func previousLine(_ m: Moment) -> Range<Int>? {
        let end = m.line.lowerBound
        let lines = NowPlaying.shared.wordLines
        guard end > 0, lines.count == m.words.count,
              m.words[end].start - m.words[end - 1].end < 2.5 else { return nil }
        var first = end - 1
        while first > 0 && lines[first - 1] == lines[end - 1] { first -= 1 }
        return first..<end
    }

    @ViewBuilder
    private func line(_ m: Moment, _ range: Range<Int>, now: Double, leaving: Double) -> some View {
        let strings = range.map { word(m, $0) }
        let characters = strings.reduce(0) { $0 + $1.count + 1 }
        let width = m.size.width * 0.86
        let out = smoother(leaving)
        switch style {
        case "softblur":
            let size = TrendLyrics.fit(characters, size: big, width: width)
            flow(range, size) { i in
                // Starts a touch before the word is sung, so it's in focus as you hear it.
                let e = smoother((now - m.words[i].start + 0.16) / 0.6)
                text(word(m, i), size, look.main)
                    .blur(radius: (1 - e) * size * 0.28)
                    .opacity(e)
                    .scaleEffect(1.08 - 0.08 * e)
                    .offset(y: (1 - e) * size * 0.16)
            }
            .shadow(color: .black.opacity(0.3), radius: size * 0.12)
            .leaving(out, size)
        case "afterglow":
            let size = TrendLyrics.fit(characters, size: big, width: width)
            // The words still to come wait for the last line to clear.
            let arrived = smoother((now - m.words[range.lowerBound].start - 0.16) / 0.5)
            flow(range, size) { i in
                let w = m.words[i]
                let e = smoother((now - w.start + 0.1) / max(min(w.end - w.start, 0.7), 0.3))
                // The light swells as the word is sung, then dies away slowly.
                let light = e * exp(-max(now - w.end, 0) * 1.1)
                text(word(m, i), size, look.main)
                    .opacity(0.22 * arrived + (0.5 + 0.28 * light) * e)
                    .shadow(color: (look.glow ?? accent).opacity(0.95 * light), radius: size * 0.1)
                    .shadow(color: (look.glow ?? accent).opacity(0.8 * light), radius: size * 0.34)
                    .scaleEffect(1 + 0.045 * light)
            }
            .leaving(out, size)
        case "editorial": editorial(m, range, strings, now: now, out: out, width: width)
        case "scribble": scribble(m, range, strings, now: now, out: out, width: width)
        default: collage(m, range, strings, now: now, out: out, width: width)
        }
    }

    private func flow<V: View>(_ range: Range<Int>, _ size: Double, spacing: Double = 0.26,
                               @ViewBuilder _ content: @escaping (Int) -> V) -> some View {
        FlowLayout(alignment: settings.v.alignment, spacing: size * spacing, lineSpacing: size * 0.08) {
            ForEach(Array(range), id: \.self) { i in content(i) }
        }
    }

    /// Magazine type: a light sans line with its strongest word set large in an italic serif.
    private func editorial(_ m: Moment, _ range: Range<Int>, _ strings: [String], now: Double, out: Double,
                           width: Double) -> some View {
        let key = TrendLyrics.key(strings)
        let count = strings.enumerated().reduce(0) { $0 + Int(Double($1.element.count + 1) * ($1.offset == key ? 1.7 : 1)) }
        let size = TrendLyrics.fit(count, size: big * 0.72, width: width)
        return flow(range, size, spacing: 0.3) { i in
            let strong = i - range.lowerBound == key
            let e = smoother((now - m.words[i].start + 0.12) / (strong ? 0.7 : 0.45))
            Text(word(m, i))
                .font(strong ? StyleValues.font(family: settings.v.myFont ? look.family : "Playfair Display", size: size * 1.75,
                                                weight: .semibold, italic: true)
                      : look.font(size))
                .foregroundStyle(strong ? look.main : look.other)
                .lineLimit(1)
                .fixedSize()
                .offset(y: (1 - e) * size * 0.45)
                .opacity(e)
                .shadow(color: .black.opacity(0.35), radius: size * 0.12, y: size * 0.03)
        }
        .leaving(out, size)
    }

    /// Written across the page a word at a time, with the strongest word ringed in pen. The pen marks are redrawn a
    /// few times a second, like hand-drawn animation.
    private func scribble(_ m: Moment, _ range: Range<Int>, _ strings: [String], now: Double, out: Double,
                          width: Double) -> some View {
        let size = TrendLyrics.fit(strings.reduce(0) { $0 + $1.count + 1 }, size: big * 1.15, width: width * 1.25)
        let key = TrendLyrics.key(strings)
        let boil = CalmMotion.shared.on ? 0 : Int(m.t * 6)
        return flow(range, size, spacing: 0.24) { i in
            let w = m.words[i]
            let written = clamp01((now - w.start + 0.08) / max(min(w.end - w.start, 0.8), 0.28))
            let ring = smoother((now - w.start - 0.15) / 0.55)
            text(word(m, i), size, look.main)
                .padding(.horizontal, size * 0.05)
                .mask(alignment: .leading) {
                    GeometryReader { geo in
                        LinearGradient(stops: [.init(color: .white, location: 0.85), .init(color: .clear, location: 1)],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 1.2 * written, height: geo.size.height * 1.4)
                            .offset(y: -geo.size.height * 0.2)
                    }
                }
                .rotationEffect(.degrees((noise(i, 311) - 0.5) * 5))
                .overlay {
                    if i - range.lowerBound == key {
                        PenRing(seed: i &* 7 &+ boil % 3).trim(from: 0, to: ring)
                            .stroke(accent, style: StrokeStyle(lineWidth: max(2, size * 0.045), lineCap: .round, lineJoin: .round))
                            .padding(.horizontal, -size * 0.18)
                            .padding(.vertical, -size * 0.02)
                    }
                }
        }
        .overlay(alignment: .bottom) {
            let last = m.words[range.upperBound - 1]
            PenLine(seed: range.lowerBound &+ boil % 3).trim(from: 0, to: smoother((now - last.start) / 0.5))
                .stroke(accent.opacity(0.9), style: StrokeStyle(lineWidth: max(2, size * 0.04), lineCap: .round))
                .frame(width: min(size * 4.5, width * 0.5), height: size * 0.2)
                .offset(y: size * 0.3)
        }
        .shadow(color: .black.opacity(0.4), radius: size * 0.08)
        .leaving(out, size)
    }

    /// Each word on its own scrap of torn paper, in whatever type it was cut from, dropped down on the beat.
    private func collage(_ m: Moment, _ range: Range<Int>, _ strings: [String], now: Double, out: Double,
                         width: Double) -> some View {
        let size = TrendLyrics.fit(strings.reduce(0) { $0 + $1.count + 2 }, size: big * 0.95, width: width * 0.9)
        let album = NowPlaying.shared.palette.first ?? .systemPink
        let papers: [(paper: Color, ink: Color)] = [
            (hexColor(0xF4EFE2), hexColor(0x17140F)), (hexColor(0x17140F), hexColor(0xF4EFE2)),
            (hexColor(0xE2482D), hexColor(0xFFF6E6)), (hexColor(0xF2C230), hexColor(0x17140F)),
            (Color(nsColor: album), TrendLyrics.ink(on: album)), (hexColor(0xDCD3BF), hexColor(0x17140F)),
        ]
        let faces = ["Anton", "Abril Fatface", "Archivo Black", "American Typewriter", "Playfair Display", "Bebas Neue"]
        return flow(range, size, spacing: 0.1) { i in
            // Neighbours always differ: each step moves on by one or two.
            let paper = papers[(i &+ Int(noise(i / 2, 321) * 2)) % papers.count]
            let face = settings.v.myFont ? look.family : faces[(i &* 2 &+ Int(noise(i, 322) * 2)) % faces.count]
            let age = now - m.words[i].start + 0.05
            let drop = settle(age / 0.45)
            let lean = (noise(i, 323) - 0.5) * 11
            Text(noise(i, 324) > 0.45 ? word(m, i).uppercased() : word(m, i))
                .font(StyleValues.font(family: face, size: size, weight: .bold, italic: false))
                .foregroundStyle(paper.ink)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, size * 0.2)
                .padding(.vertical, size * 0.04)
                .background(TornPaper(seed: i).fill(paper.paper))
                .rotationEffect(.degrees(lean + (1 - drop) * 14))
                .scaleEffect(1.35 - 0.35 * drop)
                .opacity(clamp01(age / 0.09))
                .shadow(color: .black.opacity(0.45), radius: size * (0.05 + 0.2 * max(1 - drop, 0)), y: size * 0.05)
        }
        // The old scraps slide off the page.
        .offset(y: out * m.size.height * 0.28)
        .rotationEffect(.degrees(out * 5))
        .opacity((1 - out) * (1 - out))
    }
}

/// A rectangle with ragged edges, the same every time for the same seed.
struct TornPaper: Shape {
    let seed: Int

    func path(in rect: CGRect) -> Path {
        let rough = min(rect.height * 0.07, 9)
        func wobble(_ k: Int, _ side: Int) -> Double { (noise(seed &* 53 &+ k, 330 + side) - 0.5) * rough }
        let across = max(6, Int(rect.width / max(rect.height * 0.16, 4))), down = 5
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + wobble(0, 0), y: rect.minY + wobble(0, 1)))
        for k in 1...across {
            p.addLine(to: CGPoint(x: rect.minX + rect.width * Double(k) / Double(across), y: rect.minY + wobble(k, 1)))
        }
        for k in 1...down {
            p.addLine(to: CGPoint(x: rect.maxX + wobble(k, 2), y: rect.minY + rect.height * Double(k) / Double(down)))
        }
        for k in 1...across {
            p.addLine(to: CGPoint(x: rect.maxX - rect.width * Double(k) / Double(across), y: rect.maxY + wobble(k, 3)))
        }
        for k in 1..<down {
            p.addLine(to: CGPoint(x: rect.minX + wobble(k, 4), y: rect.maxY - rect.height * Double(k) / Double(down)))
        }
        p.closeSubpath()
        return p
    }
}

/// A ring drawn round a word by hand: not quite an oval, and the end runs past the start.
struct PenRing: Shape {
    let seed: Int

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let steps = 40
        for i in 0...steps {
            let u = Double(i) / Double(steps)
            let angle = -2.2 + u * 2.25 * .pi
            let swell = 0.94 + 0.1 * u + 0.03 * sin(u * 9 + Double(seed))
            let point = CGPoint(x: rect.midX + cos(angle) * rect.width / 2 * swell,
                                y: rect.midY + sin(angle) * rect.height / 2 * swell)
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        return p
    }
}

/// A quick underline with a flick back.
struct PenLine: Shape {
    let seed: Int

    func path(in rect: CGRect) -> Path {
        let j = { (k: Int) in (noise(self.seed &* 17 &+ k, 341) - 0.5) * rect.height * 0.5 }
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY + j(0)))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + j(1)), control: CGPoint(x: rect.midX, y: rect.maxY + j(2)))
        p.addQuadCurve(to: CGPoint(x: rect.minX + rect.width * 0.25, y: rect.maxY + j(3)),
                       control: CGPoint(x: rect.midX, y: rect.midY + j(4)))
        return p
    }
}
