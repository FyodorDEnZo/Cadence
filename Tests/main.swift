import AppKit
import SwiftUI

// Cadence's checks. Run with scripts/test.sh, which gives them a home folder of their own so they never touch
// your settings or lyrics. With "--pictures <folder> [names…]" it draws each preset to a file instead, to look at.

var failures = 0
var count = 0
func check(_ ok: Bool, _ what: String) {
    count += 1
    if !ok { failures += 1 }
    print("\(ok ? "✓" : "✗ FAILED:") \(what)")
}

let home = (ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? "nowhere") as NSString
func inside(_ url: URL) -> Bool {
    url.resolvingSymlinksInPath().path.hasPrefix(home.resolvingSymlinksInPath)
}
let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
guard inside(support), inside(Log.fileURL) else {
    print("Run scripts/test.sh: these checks need a home folder of their own.")
    exit(2)
}
let args = CommandLine.arguments
let domain = ProcessInfo.processInfo.processName
if !args.contains("--again") { UserDefaults.standard.removePersistentDomain(forName: domain) }
if !args.contains("--again") && !args.contains("--pictures") && !args.contains("--gallery") && !args.contains("--lyrics") {
    UserDefaults.standard.set(["artist:x": "Old", "song:youtube:q": "Vinyl", "artist:z": "Helix"], forKey: "presetRules")
    UserDefaults.standard.set(["Vortex", "Nebula"], forKey: "favouritePresets")
}

let player = NowPlaying.shared
// Made up for the tests. A blank title means Cadence never searches the web for it.
func song(_ id: String, _ title: String = " ") -> Track {
    Track(id: id, title: title, artist: "The Examples", album: "", duration: 200, artworkURL: nil)
}
let words = """
[00:10.00] Paper lanterns over the river tonight
[00:14.00] We were dancing slowly under yellow light
[00:18.00] Stay a little longer
[00:22.00] Oh
[00:30.00] Nobody remembers tomorrow
"""

// MARK: Pictures

/// A whole window with its real controls, which ImageRenderer can't draw.
@MainActor func window<V: View>(_ view: V, to file: URL) {
    let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = host
    RunLoop.main.run(until: Date() + 1.5)
    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
    host.cacheDisplay(in: host.bounds, to: rep)
    try? rep.representation(using: .png, properties: [:])?.write(to: file)
}

// --lyrics <title> <artist> <seconds>: what Find Other Lyrics gets from the real services.
if let at = args.firstIndex(of: "--lyrics") {
    let wanted = Track(id: "test:find", title: args[at + 1], artist: args[at + 2], album: "", duration: Double(args[at + 3]) ?? 0, artworkURL: nil)
    Task {
        let (found, failures) = await LRCLib.choices(title: wanted.title, artist: wanted.artist, for: wanted)
        for choice in found {
            print("\(choice.source) | \(choice.title) | \(choice.artist) | \(LyricsFinder.length(choice.length, song: wanted.duration)) | \(choice.rank) | \(LRC.parse(choice.lrc).count) lines")
        }
        print("\(found.count) found, couldn't reach: \(failures)")
        exit(0)
    }
    RunLoop.main.run()
}

if let at = args.firstIndex(of: "--gallery") {
    let ok = MainActor.assumeIsolated { Gallery.run(Array(args[(at + 1)...])) }
    UserDefaults.standard.removePersistentDomain(forName: domain)
    exit(ok ? 0 : 1)
}

if let at = args.firstIndex(of: "--pictures") {
    MainActor.assumeIsolated {
        let folder = URL(fileURLWithPath: args[at + 1])
        registerFonts()
        let names = args.count > at + 2 ? Array(args[(at + 2)...]) : Presets.starters[0].members
        for name in names {
            guard let preset = Presets.builtIn.first(where: { $0.name == name }) else { print("no preset \(name)"); continue }
            Style.shared.v = preset.values(keeping: StyleValues())
            let art = cover(Gallery.stage.first { $0.name == name }?.cover ?? 0)
            for (k, time) in [12.9, 14.22, 16.4].enumerated() {
                player.pretend(song("test:1", "Lanterns"), LRC.parse(words), at: time, artwork: art)
                let begun = Date()
                let image = picture(ClipStage(mark: false), CGSize(width: 1440, height: 900), 0.5)
                let ms = Date().timeIntervalSince(begun) * 1000  // the drawing alone: saving a PNG takes longer
                let data = image.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
                try? data?.write(to: folder.appendingPathComponent("\(name)-\(k).png"))
                print("\(name) \(time) s: \(Int(ms)) ms")
            }
            for format in CardFormat.allCases {
                guard let made = CardSong(player: player, style: Style.shared.v) else { continue }
                let data = LyricCardModel.render(LyricCard(song: made, text: Array(made.lines[0...1]), format: format, background: .look, mark: true))
                try? data?.write(to: folder.appendingPathComponent("\(name)-card-\(format.rawValue).png"))
            }
        }
        // The other two card backgrounds and the awkward cases: one word, and four long lines.
        if let made = CardSong(player: player, style: Style.shared.v) {
            let long = Array(repeating: "A much longer line that keeps on going well past where anybody would breathe", count: 4)
            for (file, text, format, background) in [("one-word", ["Oh"], CardFormat.square, CardBackground.artwork),
                                                    ("long", long, .square, .colour), ("long-story", long, .story, .artwork)] {
                try? LyricCardModel.render(LyricCard(song: made, text: text, format: format, background: background, mark: false))?
                    .write(to: folder.appendingPathComponent("card-\(file)-\(ProcessInfo.processInfo.processIdentifier).png"))
            }
        }
        let card = LyricCardModel()
        card.refresh()
        window(LyricCardView(model: card), to: folder.appendingPathComponent("window-card.png"))
        let finder = LyricsFinder()
        finder.follow(song("test:1", "Lanterns (Official Video)"))
        finder.pretend([("LRCLIB", 200.0), ("NetEase", 214.0), ("KuGou", 199.0)].map { source, length in
            LRCLib.Choice(source: source, title: "Lanterns", artist: "The Examples", length: length, lrc: words, rank: source == "NetEase" ? .wordTimed : .community)
        })
        window(LyricsFinderView(finder: finder), to: folder.appendingPathComponent("window-finder.png"))
        window(Form { Section { PresetPicker() } }.formStyle(.grouped).frame(width: 560, height: 760), to: folder.appendingPathComponent("window-looks.png"))
        window(WelcomeView(preview: {}, iconVisible: { true }, done: {}), to: folder.appendingPathComponent("window-welcome.png"))
    }
    UserDefaults.standard.removePersistentDomain(forName: domain)
    exit(0)
}

// MARK: Second run: what has to survive a restart

let timing = SongTiming.shared, memory = PresetMemory.shared, store = PresetStore.shared
if args.contains("--again") {
    check(timing.isTapped("youtube:a_b") && timing.tapped("youtube:a_b") != nil, "tapped timing for an id with _ survives a restart")
    check(timing.isAutoSyncExcluded("youtube:a_b"), "auto-sync opt-out survives a restart")
    check(store.custom.contains { $0.name == "New" } && !store.custom.contains { $0.name == "Old" }, "a renamed preset survives a restart")
    check(memory.rules["artist:x"] == "New" && memory.favourites.contains("New"), "its pin and favourite survive too")
    UserDefaults.standard.removePersistentDomain(forName: domain)
    print("\(count - failures) of \(count) passed")
    exit(failures == 0 ? 0 : 1)
}

// MARK: Log, timing and downloads

try! FileManager.default.createDirectory(at: Log.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try! Data(repeating: 97, count: 1_000_001).write(to: Log.fileURL)
Log.write("one"); Log.write("two")
check(FileManager.default.fileExists(atPath: Log.fileURL.path + ".1"), "the log rolls over past 1 MB")
check((try! Data(contentsOf: Log.fileURL)).count < 1000 && Log.tail(1).hasSuffix("two"), "and starts again small")

for id in ["youtube:a_b", "youtube:a-b", "spotify:track:x", "music:1"] {
    timing.saveTapped("[00:01.00] tap", for: id)
    check(timing.isTapped(id) && timing.isManual(id), "tapped timing is known for \(id)")
}
timing.removeTapped("youtube:a-b")
check(!timing.isTapped("youtube:a-b") && timing.isTapped("youtube:a_b"), "removing one leaves the others")
timing.setAutoSyncExcluded(true, for: "youtube:a_b")
check(timing.isAutoSyncExcluded("youtube:a_b") && !timing.isAutoSyncExcluded(nil), "a song can opt out of auto-sync")

LyricsStore.save("[00:01.00] hi", for: "s:1")
LyricsStore.markChecked("s:1")
UserLyrics.save("[00:01.00] mine", for: "s:1")
check(LyricsStore.stats().songs == 1 && LyricsStore.stats().bytes > 0, "downloaded lyrics are counted")
LyricsStore.clearDownloaded()
check(LyricsStore.load("s:1") == nil && !LyricsStore.checked("s:1"), "clearing removes downloads")
check(UserLyrics.load("s:1") != nil && timing.tapped("music:1") != nil, "clearing keeps edited and tapped lyrics")

// MARK: Lyrics parsing

let parsed = LRC.parse(words)
check(parsed.count == 5 && parsed[0].start == 10 && parsed[0].words.count == 6, "LRC lines and words")
check(LRC.parse("[01:02.50]<01:02.50>one <01:03.00>two").first?.words.last?.start == 63, "word stamps are read")
check(LRC.withoutWordStamps("[00:01.00] <00:01.00>one <00:02.00>two") == "[00:01.00] one two", "word stamps can be hidden")
check(LRC.parse("no stamps here").isEmpty && LRC.parse("").isEmpty, "plain text has no timed lines")
let spread = LRC.parse(LRC.estimated("one\ntwo\n[Chorus]\nthree", duration: 100))
check(spread.count == 3 && spread.last!.start < 100, "plain words are spread over the song")
check(LRC.text(parsed).hasPrefix("[00:10.00] Paper lanterns"), "lines go back to LRC text")
check(UpdateChecker.isNewer("1.10", than: "1.9") && !UpdateChecker.isNewer("1.3", than: "1.3"), "version comparison")

// MARK: Search again and undo

let first = song("test:undo")
LyricsStore.save(words, for: first.id)
player.pretend(first, parsed)
player.searchAgain()
check(player.lyrics.isEmpty && player.canUndoSearch && LyricsStore.load(first.id) == nil, "searching again clears the old lyrics and can be undone")
player.searchAgain()
check(player.canUndoSearch, "searching twice still keeps the originals")
player.undoSearch()
check(player.lyrics.count == 5 && LyricsStore.load(first.id) == words && LyricsStore.checked(first.id), "undo puts the lyrics back, on disk too")
check(!player.canUndoSearch, "there's nothing left to undo")
UserLyrics.save("[00:01.00] mine", for: first.id)
player.searchAgain()
check(!player.canUndoSearch && player.currentLyricLine() == "mine", "your own lyrics aren't replaced by a search")
UserLyrics.remove(first.id)

// MARK: Choosing lyrics

let tagged = LRC.named(words, "NetEase")
check(LRC.source(tagged) == "NetEase" && LRC.source(words) == nil && LRC.unnamed(tagged) == words && LRC.unnamed(words) == words, "lyrics remember where they came from")
check(LRC.parse(tagged).count == 5, "without it showing as a line")
func version(_ source: String, _ lrc: String, _ length: Double = 200) -> LRCLib.Choice {
    LRCLib.Choice(source: source, title: "Lanterns", artist: "The Examples", length: length, lrc: LRC.named(lrc, source), rank: .of(lrc, fromBackup: false))
}
let second = song("test:pick")
LyricsStore.save(words, for: second.id)
player.pretend(second, parsed)
let pick = version("KuGou", "[00:03.00] <00:03.00>Another <00:03.50>version")
player.use(pick, for: first)
check(player.lyrics.count == 5, "a choice for another song is ignored")
player.use(pick, for: second)
check(player.lyrics.count == 1 && player.lyricsSource == "KuGou, timed word by word" && LyricsStore.checked(second.id), "picked lyrics show, and say where they're from")
player.use(version("LRCLIB", "[00:05.00] Third"), for: second)
player.undoSearch()
check(player.lyrics.count == 5 && LyricsStore.load(second.id) == words && player.lyricsSource == "Downloaded", "going back after two picks restores the first lyrics")
UserLyrics.save("[00:01.00] mine", for: second.id)
player.use(pick, for: second)
check(LyricsStore.load(second.id) == words && player.hasOwnLyrics && player.lyricsSource == "Your own edit", "your own lyrics are never replaced")
UserLyrics.remove(second.id)
check(LRCLib.different([pick, pick, version("LRCLIB", words)]).count == 2, "copies are listed once")
check(pick.opening == "Another version" && LyricsFinder.length(215, song: 200) == "3:35, 15 s longer" && LyricsFinder.length(201, song: 200) == "3:21", "choices show their first words and length")

// MARK: Lyrics editor

let a = song("test:a"), b = song("test:b")
LyricsStore.save("[00:01.00] <00:01.00>alpha <00:01.50>one", for: a.id)
LyricsStore.save("[00:01.00] beta", for: b.id)
let draft = LyricsDraft()
draft.follow(a, lyrics: [])
check(draft.text == "[00:01.00] alpha one" && !draft.edited, "the editor opens on the playing song")
draft.showWordStamps(true)
check(draft.text.contains("<") && !draft.edited, "showing word stamps isn't an edit")
draft.showWordStamps(false)
check(draft.result.contains("<"), "untouched lyrics keep their word timing")
draft.follow(b, lyrics: [])
check(draft.track?.id == b.id && draft.text.contains("beta"), "with no edits it follows the next song")
draft.text = "[00:01.00] my fix"
draft.follow(a, lyrics: [])
check(draft.track?.id == b.id && draft.text == "[00:01.00] my fix", "edits stay when the song changes")
player.pretend(a, [])
player.setUserLyrics(draft.result, for: draft.track!)
check(UserLyrics.load(b.id) == "[00:01.00] my fix" && !UserLyrics.has(a.id), "and save to the song they belong to")
check(LyricsStore.load(b.id) != nil, "saving edits keeps the downloaded copy")
draft.discard()
draft.follow(a, lyrics: [])
check(draft.track?.id == a.id && draft.text.contains("alpha"), "after Save or Cancel it moves on")
player.setUserLyrics("just words", for: a)
check(UserLyrics.load(a.id)?.hasPrefix("[") == true && player.lyrics.count == 1, "plain words are timed and shown straight away")
player.setUserLyrics(nil, for: a)
check(player.currentLyricLine() == "alpha one", "going back to the downloaded lyrics works without the network")

// MARK: Presets, sharing and search

check(memory.added == ["Helix", "Vortex"], "looks you'd pinned or favourited stay in the shorter list")
func listed() -> [String] { Presets.all(keeping: Style.shared.v).map(\.name) }
check(Presets.starterNames.count == 20 && listed().count == 22, "everyone starts with 20 looks")
memory.toggleFavourite("Molten")
check(listed().contains("Molten"), "a favourite joins the list")
memory.remove("Molten")
check(!listed().contains("Molten") && !memory.favourites.contains("Molten"), "and can be taken out again")
memory.add("Nebula"); memory.add("No Such Look")
check(memory.added == ["Helix", "Vortex"], "only looks from the library are added")
let mine = Style.shared.v
Style.shared.v = Presets.builtIn.first { $0.name == "Canyon" }!.values(keeping: mine)
check(listed().contains("Canyon") && Presets.current() == "Canyon", "the look in use is always listed")
Presets.step(1)
check(memory.favourites.contains(Presets.current() ?? ""), "next look goes to a favourite")
Style.shared.v = mine
memory.toggleFavourite("Vortex"); memory.toggleFavourite("Nebula")

store.save("Old", Style.shared.v)
store.save("Taken", StyleValues())
memory.toggleFavourite("Old")
check(!store.rename("Old", to: "Taken") && !store.rename("Old", to: " ") && !store.rename("Old", to: "Nebula"), "a preset can't take a name in use")
check(store.rename("Old", to: " New ") && memory.favourites.contains("New") && memory.rules["artist:x"] == "New", "favourites and pins follow a rename")
memory.unpin("song:youtube:q")
memory.unpin("artist:z")
check(memory.pinnedRules.count == 1, "a pinned look can be removed")

var look = Presets.builtIn.first { $0.name == "Cut & Paste" }!.values(keeping: StyleValues())
look.offset = 1.5; look.syncLyrics = true; look.showOnDesktop = true
let file = try! LookFile.encode(CustomPreset(name: "Dusk", values: look))
let back = try! LookFile.decode(file)
check(back.name == "Dusk" && back.values.stageBackground == "cutpaper", "a shared look comes back the same")
check(back.values.offset == 0 && !back.values.syncLyrics && !back.values.showOnDesktop, "without your own settings in it")
func refused(_ text: String) -> Bool { (try? LookFile.decode(Data(text.utf8))) == nil }
check(refused("") && refused("{}") && refused("[1]") && refused(#"{"cadenceLook":2,"name":"x","values":{}}"#)
      && refused(#"{"cadenceLook":1,"name":"x","values":{"motion":"fast"}}"#), "damaged and newer files are refused")
let wild = try! LookFile.decode(Data(#"{"cadenceLook":1,"name":"\u0007","values":{"linesShown":900000,"stageFontSize":-5,"motion":99}}"#.utf8))
check(wild.name == "Shared Look" && wild.values.linesShown == 9 && wild.values.stageFontSize == 40 && wild.values.motion == 1, "wild numbers are held in range")
check(LookFile.freeName("Dusk", taken: ["Dusk", "Dusk 2"]) == "Dusk 3", "a taken name gets a number")

let code = try! LookFile.code(CustomPreset(name: "Dusk & Söhne", values: look))
let sent = try! LookFile.decode(code: code)
check(sent.name == "Dusk & Söhne" && sent.values == back.values, "a look fits in a link and comes back the same")
check(LookFile.code(in: URL(string: "cadence://add?look=\(code)")!) == code && LookFile.code(in: URL(string: "CADENCE://Add")!) == "", "add links are understood")
check(LookFile.code(in: URL(string: "cadence://pause?look=x")!) == nil && LookFile.code(in: URL(string: "https://add?look=x")!) == nil, "and only those")
check(["", "%%%", "e30", String(repeating: "A", count: 30_000)].allSatisfy { (try? LookFile.decode(code: $0)) == nil }, "damaged links are refused")
let strangers = Presets.builtIn.filter { preset in
    let values = preset.values(keeping: StyleValues())
    return (try? LookFile.decode(code: LookFile.code(CustomPreset(name: preset.name, values: values)))).flatMap(LookFile.known)?.name != preset.name
}
check(strangers.isEmpty, "every built-in look is recognised from its link, so adding it makes no copy \(strangers.map(\.name))")
check(LookFile.known(CustomPreset(name: "Nebula", values: back.values)) == nil, "another look with a built-in's name isn't taken for it")
let form = Website.form(name: "A+B & C", code: code)
let fields = Dictionary(uniqueKeysWithValues: URLComponents(url: form, resolvingAgainstBaseURL: false)!.queryItems!.map { ($0.name, $0.value ?? "") })
check(fields["name"] == "A+B & C" && fields["code"] == code && form.absoluteString.contains("A%2BB") && form.absoluteString.count < 7000, "the form link carries the look")

let names = Presets.builtIn.map(\.name)
check(Set(names).count == names.count, "no two presets share a name")
let grouped = Presets.groups.flatMap(\.members)
check(Set(grouped) == Set(names) && grouped.count == names.count, "every preset is in one group (\(names.count) presets)")
let layouts = Set(StyleValues.layouts.map(\.0))
let plainBackgrounds: Set = ["aurora", "album", "gradient", "custom", "black"]
for preset in Presets.builtIn {
    let v = preset.values(keeping: StyleValues())
    if !layouts.contains(v.stageLayout) || !(StyleValues.wallpapers.contains(v.stageBackground) || plainBackgrounds.contains(v.stageBackground)) {
        check(false, "\(preset.name) uses a layout and background that exist")
    }
}
check(Visuals.tags.allSatisfy { VisualLook.matched[$0] != nil && StyleValues.wallpapers.contains($0) }, "every visual has a matching lyric look")
check(Welcome.shown || WelcomeView.starters.allSatisfy(names.contains), "the welcome guide's looks exist")
let sections = Presets.sections(keeping: StyleValues()) + Presets.hidden(keeping: StyleValues())
let blurbs = Dictionary(uniqueKeysWithValues: Presets.builtIn.map { ($0.name, $0.blurb) })
check(Presets.search("NEBULA", in: sections, blurbs: blurbs).first?.name == "Nebula", "preset search ignores case")
let neon = Presets.search("neon", in: sections, blurbs: blurbs).map(\.name)
check(neon.count > 3 && Set(neon).count == neon.count, "search reads descriptions, and lists each look once")
check(Presets.search("zzz", in: sections, blurbs: blurbs).isEmpty && Presets.search("  ", in: sections, blurbs: blurbs).isEmpty, "no match, no results")

check(Presets.search("wood", in: sections, blurbs: blurbs).first?.name == "Wood Grain", "and finds looks that aren't in the lists")

// MARK: The website's looks

MainActor.assumeIsolated {
    let site = URL(fileURLWithPath: "docs/looks"), community = URL(fileURLWithPath: "community")
    let entries = Gallery.builtIn + Gallery.community(community)
    check((try? Data(contentsOf: site.appendingPathComponent("looks.json"))) == (try? Gallery.list(entries)), "the website's list is up to date (if not: scripts/gallery.sh)")
    let missing = entries.filter { entry in
        ["mp4", "jpg"].contains { !FileManager.default.fileExists(atPath: site.appendingPathComponent("previews/\(entry.slug).\($0)").path) }
    }
    check(missing.isEmpty, "every look has a preview\(missing.isEmpty ? "" : ", but not " + missing.map(\.look.name).joined(separator: ", "))")
    check(Set(entries.map(\.slug)).count == entries.count, "no two looks share a web address")

    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cadence-community-\(getpid())")
    defer { try? FileManager.default.removeItem(at: folder) }
    func form(_ name: String, _ code: String, _ about: String = "Warm <b>paper</b>") -> String {
        "### Name\r\n\r\n\(name)\r\n\r\n### Describe it\r\n\r\n\(about)\r\n\r\n### Look code\r\n\r\n```text\r\n\(code)\r\n```\r\n"
    }
    var fresh = StyleValues()
    fresh.stageBackground = "silk"; fresh.stageLayout = "collage"; fresh.customHex = "#123456"
    let good = try! LookFile.code(CustomPreset(name: "x", values: fresh))
    let taken = try? Gallery.accept(form("../Dusk Silk!", good), by: "octo-cat", into: folder)
    let filed = Gallery.community(folder).first
    check(taken?.slug == "dusk-silk" && filed?.look.values == fresh && filed?.by == "octo-cat" && filed?.about == "Warm <b>paper</b>", "a submitted look is filed under a safe name")
    @MainActor func turned(_ body: String, _ by: String = "octo-cat") -> Bool { (try? Gallery.accept(body, by: by, into: folder)) == nil }
    fresh.customHex = "#654321"
    let other = try! LookFile.code(CustomPreset(name: "x", values: fresh))
    check(turned(form("dusk silk", other)) && turned(form("Nebula", other)), "a name in use is turned down")
    check(turned(form("Copy", good)), "so is a copy")
    fresh.stageBackground = "nowhere"
    check(turned(form("Lost", try! LookFile.code(CustomPreset(name: "x", values: fresh)))) && turned(form("Bad", "abc")) && turned("") && turned(form("!!!", other)), "and a broken look")
    check(turned(form("Ok", other), "a b/c"), "and a made-up author")
    check(Gallery.community(folder).count == 1, "nothing turned down is kept")
}

// MARK: Lyric cards

check(CardSelection.toggle(3, in: nil) == 3...3 && CardSelection.toggle(3, in: 3...3) == nil, "a line can be picked and dropped")
check(CardSelection.toggle(4, in: 3...3) == 3...4 && CardSelection.toggle(2, in: 3...4) == 2...4, "neighbouring lines join")
check(CardSelection.toggle(3, in: 3...5) == 4...5 && CardSelection.toggle(5, in: 3...5) == 3...4, "either end drops off")
check(CardSelection.toggle(4, in: 3...5) == 4...4 && CardSelection.toggle(9, in: 3...5) == 9...9, "anywhere else starts again")
check(CardSelection.toggle(6, in: 2...5) == 6...6, "four lines at most")
MainActor.assumeIsolated {
    check(LyricCardModel.fileName("a/b:c", Date()).contains("abc") && !LyricCardModel.fileName("a/b", Date()).contains("/"), "card names are safe for files")
    player.pretend(song("test:card", "Lanterns"), parsed, at: 15)
    let model = LyricCardModel()
    model.refresh()
    check(model.selection == 1...1 && model.song?.lines.count == 5, "a card starts on the line being sung")
    for format in CardFormat.allCases {
        model.format = format
        let size = model.image?.representations.first.map { CGSize(width: $0.pixelsWide, height: $0.pixelsHigh) }
        check(size == format.pixels, "\(format.title) card is \(Int(format.pixels.width))×\(Int(format.pixels.height))")
    }
    player.pretend(b, [])
    model.background = .colour
    check(model.song?.track.id == "test:card" && model.image != nil, "the card survives the song changing")
    model.refresh()
    check(model.image == nil, "a song without lyrics has no card")
}

// MARK: Calmer motion, clock and lyric styles

for preset in Presets.builtIn {
    let calm = preset.values(keeping: StyleValues()).calm
    if calm.beatZoom || calm.rgbSplit || calm.motion > 0.12 || calm.particles != "none" || calm.calm != calm
        || ["tunnel", "warp", "auto", "visualmix", "vortex"].contains(calm.stageBackground) { check(false, "\(preset.name) is calm") }
}
check(true, "every preset has a calm version")
var glide = Glide()
let zero = Date()
glide.absorb(0.08, at: zero)
check(abs(glide.value(at: zero) + 0.08) < 1e-9 && glide.value(at: zero + 1) == 0, "a clock correction starts unnoticed and finishes")
var last = -1.0, backwards = false
for i in 0...120 {  // the song clock through the largest correction, then a second one halfway
    let now = zero + Double(i) / 120
    if i == 30 { glide.absorb(0.08, at: now) }
    let clock = Double(i) / 120 + (i >= 30 ? 0.16 : 0.08) + glide.value(at: now)
    if clock < last { backwards = true }
    last = clock
}
check(!backwards, "and time never runs backwards")
check(TrendLyrics.key(["we", "were", "dancing", "slowly"]) == 2 && TrendLyrics.key(["oh", "no"]) == nil && TrendLyrics.key([]) == nil, "the key word is the longest")
check(TrendLyrics.fit(10, size: 100, width: 1000) == 100 && TrendLyrics.fit(400, size: 100, width: 1000) < 60, "long lines are set smaller")
player.pretend(song("test:fade"), parsed, at: 0)
check(lineFade(player, 20) == 1 && lineFade(player, player.words.last!.end + 2.95) < 0.1, "the last word fades out")
for t in stride(from: 0.0, to: 20, by: 0.1) {
    let p = WelcomeDemo.place(t)
    if p.age < 0 || p.line > 2 { check(false, "the welcome demo at \(t) s") }
}

// MARK: Pause, links and the lock screen

player.locked = true
player.pretend(song("test:p"), parsed, playing: true)
var v = StyleValues()
v.liveWallpaper = true
check(player.stageVisible(v) == LockScreen.available, "lyrics show on the lock screen when macOS allows it (\(LockScreen.problem ?? "it does here"))")
player.paused = true
check(!player.stageVisible(v) && !player.wallpaperVisible(v), "pause hides everything")
player.previewing = true
check(player.stageVisible(v), "a preview still works while paused")
player.previewing = false
player.paused = false
check(!IdleLyrics.enabled && IdleLyrics.active == !LockScreen.available, "away lyrics step in only when the lock screen can't be used")
check(CadenceLink(URL(string: "cadence://next-look")!) == .nextLook && CadenceLink(URL(string: "CADENCE://Pause")!) == .pause, "links are understood")
check(CadenceLink(URL(string: "cadence://erase")!) == nil && CadenceLink(URL(string: "https://pause")!) == nil, "anything else is ignored")
UserDefaults.standard.set(17, forKey: ClipRecorder.lengthKey)
check(ClipRecorder.seconds == 10, "an odd clip length falls back to 10 s")

print("\(count - failures) of \(count) passed")
exit(failures == 0 ? 0 : 1)
