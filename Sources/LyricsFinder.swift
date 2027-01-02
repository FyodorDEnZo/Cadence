import AppKit
import SwiftUI

// MARK: - Choosing lyrics by hand

/// A search for the playing song's lyrics under a title and artist you can change, for when the automatic one found
/// the wrong song or nothing: video titles are often messy.
@MainActor
final class LyricsFinder: ObservableObject {
    @Published private(set) var track: Track?
    @Published var title = ""
    @Published var artist = ""
    @Published private(set) var results: [LRCLib.Choice] = []
    @Published private(set) var searching = false
    @Published private(set) var note = ""
    @Published private(set) var chosen: UUID?
    private var search: Task<Void, Never>?

    /// Starts afresh on another song; the same one keeps what you typed and found.
    func follow(_ playing: Track?) {
        guard playing?.id != track?.id else { return }
        search?.cancel()
        track = playing
        title = playing.map { LRCLib.clean($0.title) } ?? ""
        artist = playing?.artist ?? ""
        results = []
        searching = false
        note = ""
        chosen = nil
    }

    var ready: Bool { track != nil && !searching && !title.trimmingCharacters(in: .whitespaces).isEmpty }

    func find() {
        guard ready, let track else { return }
        let title = title.trimmingCharacters(in: .whitespaces), artist = artist.trimmingCharacters(in: .whitespaces)
        searching = true
        note = ""
        results = []
        chosen = nil
        search = Task {
            let (found, failures) = await LRCLib.choices(title: title, artist: artist, for: track)
            guard !Task.isCancelled, self.track?.id == track.id else { return }
            searching = false
            results = found
            note = Self.note(found.count, failures)
        }
    }

    static func note(_ count: Int, _ failures: [String]) -> String {
        let down = failures.isEmpty ? "" : " Couldn't reach \(failures.joined(separator: " or ")), so there may be more."
        return count == 0 ? "No timed lyrics found. Try fewer words, or leave the artist empty." + down : down.trimmingCharacters(in: .whitespaces)
    }

    func use(_ choice: LRCLib.Choice) {
        guard let track else { return }
        NowPlaying.shared.use(choice, for: track)
        chosen = choice.id
    }

    func undo() {
        NowPlaying.shared.undoSearch()
        chosen = nil
    }

    /// How a version's length compares with the song, since a different cut has different timing.
    nonisolated static func length(_ seconds: Double, song: Double) -> String {
        let text = String(format: "%d:%02d", Int(seconds.rounded()) / 60, Int(seconds.rounded()) % 60)
        let gap = Int((seconds - song).rounded())
        guard song > 0, seconds > 0, abs(gap) > 4 else { return text }
        return "\(text), \(abs(gap)) s \(gap > 0 ? "longer" : "shorter")"
    }

    #if TESTING
    func pretend(_ found: [LRCLib.Choice]) { results = found }
    #endif
}

struct LyricsFinderView: View {
    @ObservedObject var finder: LyricsFinder
    @ObservedObject private var player = NowPlaying.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let track = finder.track {
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title).font(.headline).lineLimit(1)
                    Text("Lyrics now: \(player.lyricsSource ?? "none")").font(.subheadline).foregroundStyle(.secondary)
                }
                HStack {
                    TextField("Title", text: $finder.title).onSubmit(finder.find)
                    TextField("Artist", text: $finder.artist).onSubmit(finder.find)
                    Button("Search", action: finder.find).buttonStyle(.borderedProminent).disabled(!finder.ready)
                }
                .textFieldStyle(.roundedBorder)
                if player.hasOwnLyrics {
                    Text("This song uses lyrics you edited or timed yourself. To pick others, first choose Use Downloaded Lyrics in Edit Lyrics, or remove your tapped timing in Settings › Timing.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                ScrollView {
                    LazyVStack(spacing: 8) { ForEach(finder.results) { row($0, song: track) } }
                }
                .frame(height: 320)
                .overlay {
                    if finder.searching {
                        ProgressView("Searching…")
                    } else if finder.results.isEmpty {
                        Text(finder.note.isEmpty ? "Fix the title or artist if they look wrong, then search." : finder.note)
                            .foregroundStyle(.secondary).multilineTextAlignment(.center).padding(40)
                    }
                }
                HStack {
                    if !finder.results.isEmpty { Text(finder.note).font(.caption).foregroundStyle(.secondary) }
                    Spacer()
                    if player.canUndoSearch { Button("Go Back to the Last Lyrics", action: finder.undo) }
                }
            } else {
                Text("Play a song to find lyrics for it.").foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .frame(width: 600)
        // @Published fires before the value is stored, so look on the next turn.
        .onReceive(player.$track.map { $0?.id }.removeDuplicates()) { _ in
            DispatchQueue.main.async { finder.follow(player.track) }
        }
    }

    private func row(_ choice: LRCLib.Choice, song: Track) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(choice.title) — \(choice.artist)").fontWeight(.semibold).lineLimit(1)
                Text(choice.opening).font(.callout).lineLimit(1)
                Text([choice.source, LyricsFinder.length(choice.length, song: song.duration),
                      choice.rank == .wordTimed ? "timed word by word" : nil].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if finder.chosen == choice.id {
                Label("In use", systemImage: "checkmark").foregroundStyle(.secondary)
            } else {
                Button("Use") { finder.use(choice) }
                    .disabled(player.hasOwnLyrics)
                    .accessibilityLabel("Use \(choice.title) by \(choice.artist) from \(choice.source)")
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(finder.chosen == choice.id ? 0.1 : 0.05)))
    }
}

@MainActor
final class LyricsFinderWindow: NSWindow {
    private let finder = LyricsFinder()

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 600, height: 500), styleMask: [.titled, .closable],
                   backing: .buffered, defer: false)
        title = "Find Other Lyrics"
        isReleasedWhenClosed = false
        contentViewController = NSHostingController(rootView: LyricsFinderView(finder: finder))
        center()
    }

    func open() {
        finder.follow(NowPlaying.shared.track)
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
    }
}
