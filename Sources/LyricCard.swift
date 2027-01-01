import AppKit
import SwiftUI

// MARK: - Lyric cards

/// A still picture of a line or two of the song, over your current look or the album art, sized for posting.
enum CardFormat: String, CaseIterable, Identifiable {
    case portrait, square, story

    var id: String { rawValue }

    var title: String {
        switch self {
        case .portrait: return "Portrait 4:5"
        case .square: return "Square"
        case .story: return "Story 9:16"
        }
    }

    /// Picture size in pixels.
    var pixels: CGSize {
        switch self {
        case .portrait: return CGSize(width: 1080, height: 1350)
        case .square: return CGSize(width: 1080, height: 1080)
        case .story: return CGSize(width: 1080, height: 1920)
        }
    }

    static let scale: CGFloat = 1.5
    var points: CGSize { CGSize(width: pixels.width / Self.scale, height: pixels.height / Self.scale) }
}

enum CardBackground: String, CaseIterable, Identifiable {
    case look, artwork, colour

    var id: String { rawValue }

    var title: String {
        switch self {
        case .look: return "My look"
        case .artwork: return "Album art"
        case .colour: return "Colours"
        }
    }
}

/// Which lines are on the card: always a run of neighbouring ones, so it reads as part of the song.
enum CardSelection {
    static let most = 4

    /// Tapping a line next to the run extends it, an end line drops off, and anything else starts again there.
    static func toggle(_ index: Int, in range: ClosedRange<Int>?) -> ClosedRange<Int>? {
        guard let range else { return index...index }
        if range.contains(index) {
            if range.count == 1 { return nil }
            if index == range.lowerBound { return (index + 1)...range.upperBound }
            if index == range.upperBound { return range.lowerBound...(index - 1) }
            return index...index
        }
        guard range.count < most else { return index...index }
        if index == range.lowerBound - 1 { return index...range.upperBound }
        if index == range.upperBound + 1 { return range.lowerBound...index }
        return index...index
    }
}

/// Everything a card draws, copied when it's made: the song can move on while you're choosing your line.
struct CardSong {
    let track: Track
    let lines: [String]
    /// The line being sung when the card was opened.
    let current: Int?
    let style: StyleValues
    var artwork: NSImage?
    var palette: [NSColor]
    /// The current look drawn once per shape.
    var looks: [CardFormat: NSImage] = [:]

    @MainActor init?(player: NowPlaying, style: StyleValues, at date: Date = Date()) {
        guard let track = player.track else { return nil }
        let time = player.lyricTime(at: date)
        let sung = player.lyrics.filter { !$0.words.isEmpty }
        self.track = track
        self.style = style
        lines = sung.map { style.display($0.words.map(\.text).joined(separator: " ")) }
        current = sung.lastIndex { $0.start <= time } ?? (sung.isEmpty ? nil : 0)
        artwork = player.artwork
        palette = player.palette
        for format in CardFormat.allCases {
            let size = format.points
            let renderer = ImageRenderer(content: ZStack {
                Color.black
                StageBackground(date: date, time: time)
                StageEffects(date: date, time: time)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .environment(\.isClip, true)
            .environment(\.isStage, true))
            renderer.scale = CardFormat.scale
            renderer.isOpaque = true
            looks[format] = renderer.nsImage
        }
    }

    init(track: Track, lines: [String], current: Int?, style: StyleValues, artwork: NSImage?, palette: [NSColor]) {
        self.track = track
        self.lines = lines
        self.current = current
        self.style = style
        self.artwork = artwork
        self.palette = palette
    }
}

struct LyricCard: View {
    let song: CardSong
    let text: [String]
    let format: CardFormat
    let background: CardBackground
    let mark: Bool

    var body: some View {
        let size = format.points
        let s = song.style
        let longest = text.map(\.count).max() ?? 0
        // Short lines go big, and no single word may be wider than the card.
        let start = size.width * (longest < 18 && text.count < 3 ? 0.125 : longest < 34 ? 0.1 : 0.078)
        let word = text.flatMap { $0.split(separator: " ") }.map(\.count).max() ?? 1
        let base = min(start, size.width * 0.84 / (Double(max(word, 1)) * 0.78))
        ZStack {
            backdrop(size)
            LinearGradient(colors: [.black.opacity(0.35), .black.opacity(0.15), .black.opacity(0.6)],
                           startPoint: .top, endPoint: .bottom)
            VStack(alignment: s.horizontal, spacing: 0) {
                Spacer(minLength: 0)
                // The biggest size at which every line fits, the same for all of them.
                ViewThatFits(in: .vertical) {
                    ForEach([1, 0.9, 0.8, 0.7, 0.6, 0.5, 0.42, 0.34], id: \.self) { scale in
                        lyrics(base * scale)
                    }
                }
                .foregroundStyle(Color.white)
                .shadow(color: .black.opacity(0.55), radius: 14, y: 3)
                .layoutPriority(1)
                Spacer(minLength: 24)
                footer(size)
            }
            .padding(.horizontal, size.width * 0.08)
            // Stories are covered by the app's own controls at the very top and bottom.
            .padding(.top, size.height * (format == .story ? 0.13 : 0.07))
            .padding(.bottom, size.height * (format == .story ? 0.13 : 0.06))
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    private func lyrics(_ size: Double) -> some View {
        let s = song.style
        return VStack(alignment: s.horizontal, spacing: size * 0.3) {
            ForEach(Array(text.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(s.font(size: size))
                    .tracking(s.tracking)
                    .multilineTextAlignment(s.alignment == "leading" ? .leading : s.alignment == "trailing" ? .trailing : .center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: s.frameAlignment)
            }
        }
    }

    private func footer(_ size: CGSize) -> some View {
        HStack(spacing: 14) {
            if let art = song.artwork {
                Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: 58, height: 58)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(song.track.title).font(.system(size: 20, weight: .bold, design: .rounded)).lineLimit(1)
                Text(song.track.artist).font(.system(size: 16, weight: .medium, design: .rounded)).opacity(0.75).lineLimit(1)
            }
            Spacer(minLength: 8)
            if mark {
                Label("Cadence", systemImage: "music.mic")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .opacity(0.75)
                    .fixedSize()
            }
        }
        .foregroundStyle(Color.white)
        .shadow(color: .black.opacity(0.5), radius: 8, y: 1)
    }

    @ViewBuilder
    private func backdrop(_ size: CGSize) -> some View {
        if background == .look, let look = song.looks[format] {
            Image(nsImage: look).resizable().frame(width: size.width, height: size.height)
        } else if background == .artwork, let art = song.artwork {
            Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                .frame(width: size.width, height: size.height)
                .scaleEffect(1.15)
                .blur(radius: 26)
                .clipped()
        } else {
            let colors = song.palette.map { Color(nsColor: $0.blended(withFraction: 0.25, of: .black) ?? $0) }
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

@MainActor
final class LyricCardModel: ObservableObject {
    @Published private(set) var song: CardSong?
    @Published var selection: ClosedRange<Int>? { didSet { draw() } }
    @Published var format = CardFormat.portrait { didSet { draw() } }
    @Published var background = CardBackground.look { didSet { draw() } }
    @Published private(set) var image: NSImage?
    @Published var note = ""
    private var png: Data?

    /// Takes the playing song, its current line and the current look.
    func refresh() {
        song = CardSong(player: NowPlaying.shared, style: Style.shared.v)
        note = ""
        selection = song?.current.map { $0...$0 }
    }

    /// The artwork can arrive a moment after the song starts.
    func artworkArrived() {
        guard let song, song.track.id == NowPlaying.shared.track?.id, song.artwork == nil,
              NowPlaying.shared.artwork != nil else { return }
        let keep = selection
        refresh()
        if let keep, let count = self.song?.lines.count, keep.upperBound < count { selection = keep }
    }

    func draw() {
        guard let song, let selection, selection.upperBound < song.lines.count else {
            image = nil
            png = nil
            return
        }
        png = Self.render(LyricCard(song: song, text: Array(song.lines[selection]), format: format, background: background,
                                    mark: ClipRecorder.withMark))
        image = png.flatMap(NSImage.init(data:))
    }

    static func render(_ card: LyricCard) -> Data? {
        let renderer = ImageRenderer(content: card)
        renderer.scale = CardFormat.scale
        renderer.isOpaque = true
        return renderer.cgImage.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
    }

    func copy() {
        guard let png else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(png, forType: .png)
        note = "Copied. Paste it into a message or post."
    }

    /// Writes the picture to Pictures › Cadence, like clips go to Movies › Cadence.
    func save() {
        let folder = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Cadence", isDirectory: true)
        guard let url = write(to: folder) else { return }
        note = "Saved to Pictures › Cadence."
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func share() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Cadence Cards", isDirectory: true)
        guard let url = write(to: folder), let view = NSApp.keyWindow?.contentView else { return }
        let mouse = view.convert(NSApp.keyWindow?.mouseLocationOutsideOfEventStream ?? .zero, from: nil)
        NSSharingServicePicker(items: [url]).show(relativeTo: NSRect(origin: mouse, size: NSSize(width: 1, height: 1)),
                                                  of: view, preferredEdge: .maxY)
    }

    private func write(to folder: URL) -> URL? {
        guard let png, let song else { return nil }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(Self.fileName(song.track.title, Date()))
            try png.write(to: url, options: .atomic)
            return url
        } catch {
            note = "Couldn't save the card: \(error.localizedDescription)"
            Log.write("lyric card: \(error.localizedDescription)")
            return nil
        }
    }

    static func fileName(_ title: String, _ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let safe = title.components(separatedBy: CharacterSet(charactersIn: "/:\\?%*|\"<>").union(.newlines)).joined()
        return "Cadence – \(safe.prefix(60)) – \(formatter.string(from: date)).png"
    }
}

struct LyricCardView: View {
    @ObservedObject var model: LyricCardModel
    @ObservedObject private var player = NowPlaying.shared
    @AppStorage(ClipRecorder.markKey) private var mark = true

    var body: some View {
        HStack(spacing: 0) {
            preview
                .frame(width: 400)
                .frame(maxHeight: .infinity)
                .background(Color.primary.opacity(0.06))
            Divider()
            options.frame(width: 340)
        }
        .frame(height: 600)
        .onReceive(player.$artwork) { _ in DispatchQueue.main.async { model.artworkArrived() } }
    }

    private var preview: some View {
        Group {
            if let image = model.image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .shadow(color: .black.opacity(0.3), radius: 14, y: 6)
                    .padding(24)
                    .accessibilityLabel("Lyric card preview")
            } else {
                Text(model.song == nil ? "Play a song to make a card."
                     : model.song?.lines.isEmpty == true ? "This song has no lyrics yet." : "Pick a line.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let song = model.song {
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.track.title).font(.headline).lineLimit(1)
                    Text(song.track.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Picker("Shape", selection: $model.format) {
                ForEach(CardFormat.allCases) { Text($0.title).tag($0) }
            }
            Picker("Background", selection: $model.background) {
                ForEach(CardBackground.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Text("Pick up to \(CardSelection.most) lines in a row").font(.caption).foregroundStyle(.secondary)
            lines
            Toggle("Small Cadence mark", isOn: $mark)
                .onChange(of: mark) { model.draw() }
            Button("Use the Current Song and Look") { model.refresh() }
                .help("Starts again with what's playing now and how Cadence looks now")
            HStack {
                Button("Copy") { model.copy() }.keyboardShortcut("c", modifiers: .command)
                Button("Share…") { model.share() }
                Spacer()
                Button("Save") { model.save() }
                    .keyboardShortcut("s", modifiers: .command)
                    .buttonStyle(.borderedProminent)
            }
            .disabled(model.image == nil)
            Text(model.note).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .padding(18)
    }

    private var lines: some View {
        ScrollViewReader { scroller in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array((model.song?.lines ?? []).enumerated()), id: \.offset) { index, line in
                        let on = model.selection?.contains(index) == true
                        Button { model.selection = CardSelection.toggle(index, in: model.selection) } label: {
                            Text(line)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 7).fill(on ? Color.accentColor.opacity(0.25) : .clear))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .id(index)
                    }
                }
                .padding(4)
            }
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
            .onAppear { scroll(scroller) }
            .onChange(of: model.song?.track.id) { scroll(scroller) }
        }
    }

    private func scroll(_ scroller: ScrollViewProxy) {
        guard let line = model.song?.current else { return }
        DispatchQueue.main.async { scroller.scrollTo(line, anchor: .center) }
    }
}

@MainActor
final class LyricCardWindow: NSWindow {
    private let model = LyricCardModel()

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 741, height: 600), styleMask: [.titled, .closable],
                   backing: .buffered, defer: false)
        title = "Lyric Card"
        isReleasedWhenClosed = false
        contentViewController = NSHostingController(rootView: LyricCardView(model: model))
        center()
    }

    func open() {
        if !isVisible { model.refresh() }
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
    }
}
