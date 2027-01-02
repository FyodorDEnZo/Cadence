import AppKit
import SwiftUI

// MARK: - Welcome

/// The first-launch guide: what Cadence does, the two permissions it needs (and why), and how to try it.
/// Cadence has no window or Dock icon of its own, so without this a new user sees nothing happen.
/// Shown once; the menu's Welcome Guide… opens it again.
final class Welcome {
    static let shownKey = "welcomeShown"
    static var shown: Bool { UserDefaults.standard.bool(forKey: shownKey) }

    private var window: NSWindow?

    func show(preview: @escaping () -> Void, iconVisible: @escaping () -> Bool) {
        if window == nil {
            let view = WelcomeView(preview: preview, iconVisible: iconVisible, done: { [weak self] in self?.window?.close() })
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Welcome to Cadence"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        UserDefaults.standard.set(true, forKey: Self.shownKey)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

/// Whether Cadence may control a player app, without asking.
enum PlayerAccess: Equatable {
    case allowed, denied, notAsked, notRunning, checking

    static func check(_ bundleID: String) -> PlayerAccess {
        guard NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == bundleID }) else { return .notRunning }
        var target = AEAddressDesc()
        let created = bundleID.withCString {
            AECreateDesc(DescType(typeApplicationBundleID), $0, bundleID.utf8.count, &target)
        }
        guard created == noErr else { return .notAsked }
        defer { AEDisposeDesc(&target) }
        switch AEDeterminePermissionToAutomateTarget(&target, AEEventClass(typeWildCard), AEEventID(typeWildCard), false) {
        case noErr: return .allowed
        case OSStatus(errAEEventNotPermitted): return .denied
        default: return .notAsked
        }
    }
}

struct WelcomeView: View {
    let preview: () -> Void
    let iconVisible: () -> Bool
    let done: () -> Void

    @ObservedObject private var style = Style.shared
    @State private var page = 0
    @State private var hovered: String?
    @State private var spotify = PlayerAccess.checking
    @State private var music = PlayerAccess.checking
    @State private var hearing = false
    @State private var iconShown = true
    @State private var checkingAccess = false
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch page {
                case 0: intro
                case 1: looks
                case 2: permissions
                default: tryIt
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(28)

            Divider()
            HStack {
                HStack(spacing: 6) {
                    ForEach(0..<4) { i in
                        Circle().fill(i == page ? Color.accentColor : Color.secondary.opacity(0.3)).frame(width: 7, height: 7)
                    }
                }
                Spacer()
                if page > 0 { Button("Back") { page -= 1 } }
                Button(page < 3 ? "Continue" : "Done") {
                    if page < 3 { page += 1 } else { done() }
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(width: 560, height: 560)
        .onAppear(perform: refresh)
        .onReceive(tick) { _ in refresh() }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 16) {
            WelcomeDemo(look: style.v)
                .frame(height: 190)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text("Lyrics on your lock screen")
                .font(.system(size: 26, weight: .bold, design: .rounded))
            Text("While Spotify, Apple Music or YouTube plays, Cadence fills your lock screen with the song's lyrics, animated word by word, over artwork that moves with the beat.")
                .fixedSize(horizontal: false, vertical: true)
            row("menubar.arrow.up.rectangle", "It lives in the menu bar",
                "Look for the 🎤 at the top right of your screen. There's no Dock icon or main window.")
            if !iconShown {
                VStack(alignment: .leading, spacing: 8) {
                    Label("macOS is hiding the 🎤 right now", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange).font(.headline)
                    Text("Turn Cadence on under Allow in the Menu Bar, or make room if your menu bar is full (icons beside the camera notch get hidden). Opening Cadence again from Applications always brings up its settings.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Button("Open Menu Bar Settings") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension")!)
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.1)))
            }
        }
    }

    /// Six looks that show the range, rather than all of them at once.
    static let starters = ["Soft Focus", "Cut & Paste", "Nebula", "Camcorder", "Northern Lights", "Chrome"]

    private var looks: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Pick a look to start with")
                .font(.system(size: 24, weight: .bold, design: .rounded))
            Text("There are more in 🎤 › Presets and nearly 100 on the website. Change your mind any time.").foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                ForEach(Self.starters, id: \.self) { name in
                    if let preset = Presets.builtIn.first(where: { $0.name == name }) {
                        let values = preset.values(keeping: style.v)
                        let chosen = style.v == values
                        Button { style.v = values } label: {
                            VStack(spacing: 6) {
                                PresetThumb(values: values, symbol: preset.symbol, size: CGSize(width: 156, height: 98),
                                            live: hovered == name)
                                Text(name).font(.headline)
                            }
                            .padding(6)
                            .background(RoundedRectangle(cornerRadius: 12).stroke(chosen ? Color.accentColor : .clear, lineWidth: 3))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .onHover { hovered = $0 ? name : (hovered == name ? nil : hovered) }
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                    }
                }
            }
            Text("Or press Continue to keep the one you have.").font(.callout).foregroundStyle(.secondary)
        }
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Two permissions")
                .font(.system(size: 24, weight: .bold, design: .rounded))
            Text("macOS asks for these the first time. Nothing is sent anywhere, and nothing is saved unless you record a clip.")
                .foregroundStyle(.secondary)
            permissionRow(
                icon: "music.note", title: "Control Spotify and Music",
                why: "To read which song is playing and where it's up to, so the lyrics stay in time.",
                status: playerStatus, ok: spotify == .allowed || music == .allowed,
                action: playerAction)
            permissionRow(
                icon: "waveform", title: "Hear the music (optional)",
                why: "So the visuals hit on the beat and lyric timing can be checked against the singing. Without it, Cadence follows the lyric timing.",
                status: hearing ? "Hearing the music"
                    : NowPlaying.shared.isPlaying ? "Music is playing but Cadence hears silence: allow it in Privacy & Security, or an audio app that processes sound (like an equalizer) may be blocking it"
                    : "Not hearing anything yet — play a song",
                ok: hearing,
                action: audioAction)
        }
    }

    private var tryIt: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Try it")
                .font(.system(size: 24, weight: .bold, design: .rounded))
            row("play.circle", "Play a song", "In Spotify, Apple Music, or YouTube in your browser.")
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "eye").font(.title2).frame(width: 30)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Preview it here").font(.headline)
                    Text("Shows the lock-screen view on your desktop for 10 seconds.").foregroundStyle(.secondary)
                    Button("Preview Lock Screen", action: preview)
                }
            }
            row("lock", "Lock your Mac", "Press ⌃⌘Q with music playing. Hover the bottom of the screen for controls.")
            row("sparkles", "Make it yours",
                "🎤 › Presets for nearly 100 looks (♥ your favourites, ⌃⌥] and ⌃⌥[ to switch), Record a Clip or Make a Lyric Card to share, and Lyrics When I'm Away.")
        }
    }

    private func row(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title2).frame(width: 30)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func permissionRow(icon: String, title: String, why: String, status: String, ok: Bool,
                               action: (String, () -> Void)?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title2).frame(width: 30)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(why).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Label(status, systemImage: ok ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(ok ? Color.green : Color.secondary)
                if let action { Button(action.0, action: action.1) }
            }
        }
    }

    private var playerStatus: String {
        if spotify == .allowed || music == .allowed {
            return "Allowed" + (spotify == .allowed && music == .allowed ? " for both" : spotify == .allowed ? " for Spotify" : " for Music")
        }
        if spotify == .denied || music == .denied { return "Turned off — allow Cadence under Automation" }
        if spotify == .notRunning && music == .notRunning { return "Open Spotify or Music, then allow it" }
        return "Not allowed yet"
    }

    private var audioAction: (String, () -> Void)? {
        guard !hearing else { return nil }
        let open: () -> Void = {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture")!)
        }
        return ("Open Privacy Settings", open)
    }

    private var playerAction: (String, () -> Void)? {
        if spotify == .allowed || music == .allowed { return nil }
        if spotify == .denied || music == .denied {
            return ("Open Automation Settings", {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
            })
        }
        return ("Allow", {
            DispatchQueue.global().async {
                for id in ["com.spotify.client", "com.apple.Music"] where PlayerAccess.check(id) == .notAsked {
                    Player.requestPermission(bundleID: id)
                }
            }
        })
    }

    private func refresh() {
        iconShown = iconVisible()
        hearing = AudioPulse.shared.snapshot() != nil
        // The permission check can be slow (or hang); never on the main thread.
        guard !checkingAccess else { return }
        checkingAccess = true
        DispatchQueue.global().async {
            let s = PlayerAccess.check("com.spotify.client"), m = PlayerAccess.check("com.apple.Music")
            DispatchQueue.main.async { spotify = s; music = m; checkingAccess = false }
        }
    }
}

/// A few words lighting up over the chosen visual, so the first thing you see is what Cadence does. It needs no
/// music and no permissions.
struct WelcomeDemo: View {
    let look: StyleValues
    @ObservedObject private var calm = CalmMotion.shared
    private static let lines = [["Your", "music,"], ["word", "by", "word,"], ["on", "your", "lock", "screen"]]
    private static let beat = 0.42

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1 / 30, paused: calm.on)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let (line, sung, age) = Self.place(calm.on ? .infinity : t)
                ZStack {
                    VisualScene(kind: PresetThumbs.kind(look) ?? "nebula",
                                art: NowPlaying.shared.artwork ?? NSImage(size: NSSize(width: 8, height: 8)), size: geo.size,
                                t: calm.on ? 12 : t.truncatingRemainder(dividingBy: 3600), motion: calm.on ? 0 : 0.6,
                                kick: calm.on ? 0 : exp(-age * 5) * 0.6, beatAge: age, bands: [])
                    HStack(spacing: 12) {
                        ForEach(Array(Self.lines[line].enumerated()), id: \.offset) { i, word in
                            Text(word)
                                .opacity(i <= sung ? 1 : 0.3)
                                .scaleEffect(i == sung && !calm.on ? 1 + 0.12 * exp(-age * 7) : 1)
                        }
                    }
                    .font(.system(size: 38, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.white)
                    .shadow(color: .black.opacity(0.6), radius: 10, y: 2)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Demo: your music, word by word, on your lock screen")
    }

    /// The line showing, the word being sung in it and how long ago that word began. Each line rests for two beats.
    static func place(_ t: Double) -> (line: Int, sung: Int, age: Double) {
        guard t.isFinite else { return (lines.count - 1, lines[lines.count - 1].count - 1, 10) }
        let total = lines.reduce(0) { $0 + $1.count + 2 }
        var beats = (t / beat).truncatingRemainder(dividingBy: Double(total))
        for (i, line) in lines.enumerated() {
            let length = Double(line.count + 2)
            if beats < length {
                let sung = min(Int(beats), line.count - 1)
                return (i, sung, (beats - Double(sung)) * beat)
            }
            beats -= length
        }
        return (0, 0, 0)
    }
}
