import AppKit
import SwiftUI

// The website's looks page: its list of looks, and a short moving preview of each, drawn by Cadence itself with
// made-up words and artwork. Run with scripts/gallery.sh.

func registerFonts() {
    for font in (try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: "Fonts"), includingPropertiesForKeys: nil)) ?? []
    where font.pathExtension == "ttf" { CTFontManagerRegisterFontsForURL(font as CFURL, .process, nil) }
}

@MainActor func cover(_ kind: Int = 0) -> NSImage { ImageRenderer(content: Cover(kind: kind)).nsImage! }

@MainActor func picture<V: View>(_ view: V, _ size: CGSize, _ scale: CGFloat = 1) -> CGImage? {
    let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
    renderer.scale = scale
    return renderer.cgImage
}

@MainActor enum Gallery {
    struct Entry {
        let look: CustomPreset
        let about: String
        let group: String
        var by: String?
        var slug: String { Gallery.slug(look.name) }
    }

    nonisolated static func slug(_ name: String) -> String {
        name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
            .split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.joined(separator: "-")
    }

    /// Cadence's own looks, in the website's order.
    static var builtIn: [Entry] {
        Presets.groups.flatMap { group in
            group.members.compactMap { name in
                Presets.builtIn.first { $0.name == name }.map {
                    Entry(look: CustomPreset(name: name, values: $0.values(keeping: StyleValues())), about: $0.blurb, group: group.name)
                }
            }
        }
    }

    /// Looks people sent, one .cadencelook file each with who it's by.
    static func community(_ folder: URL) -> [Entry] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == LookFile.fileExtension }.sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { url in
                guard let data = try? Data(contentsOf: url), let look = try? LookFile.decode(data),
                      let file = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    print("can't read \(url.lastPathComponent)")
                    return nil
                }
                return Entry(look: look, about: file["about"] as? String ?? "", group: "From the Community", by: file["by"] as? String)
            }
    }

    static func list(_ entries: [Entry]) throws -> Data {
        let looks: [[String: Any]] = try entries.map { entry in
            var item: [String: Any] = ["slug": entry.slug, "about": entry.about, "group": entry.group,
                                       "look": try JSONSerialization.jsonObject(with: LookFile.encode(entry.look))]
            item["by"] = entry.by
            if entry.by == nil && Presets.starterNames.contains(entry.look.name) { item["included"] = true }
            return item
        }
        return try JSONSerialization.data(withJSONObject: ["looks": looks], options: [.sortedKeys, .withoutEscapingSlashes])
    }

    // MARK: Commands

    /// list <site> <community> — writes looks.json
    /// draw <site> <community> <part> <parts> [--again] — draws missing previews (all with --again), sharing the work
    /// stage <folder> <part> <parts> [slugs…] — draws the home page's looks
    /// cover <file> — draws the album cover on the home page's desktop
    /// choir <folder> <part> <parts> — draws every look singing the home page's lines, small, for its wall
    /// accept <submission> <author> <community> — checks a submitted look and files it
    static func run(_ args: [String]) -> Bool {
        do {
            switch args.first {
            case "list":
                let entries = builtIn + community(URL(fileURLWithPath: args[2]))
                try list(entries).write(to: URL(fileURLWithPath: args[1]).appendingPathComponent("looks.json"))
                let slugs = Set(entries.map(\.slug)), previews = URL(fileURLWithPath: args[1]).appendingPathComponent("previews")
                for file in (try? FileManager.default.contentsOfDirectory(at: previews, includingPropertiesForKeys: nil)) ?? []
                where ["mp4", "jpg"].contains(file.pathExtension) && !slugs.contains(file.deletingPathExtension().lastPathComponent) {
                    try FileManager.default.removeItem(at: file)
                }
                print("\(entries.count) looks")
            case "draw":
                registerFonts()
                let site = URL(fileURLWithPath: args[1]), part = Int(args[3])!, parts = Int(args[4])!
                let missing = (builtIn + community(URL(fileURLWithPath: args[2]))).enumerated().filter { _, entry in
                    args.contains("--again") || !FileManager.default.fileExists(atPath: site.appendingPathComponent("previews/\(entry.slug).mp4").path)
                }
                for (k, item) in missing.enumerated() where k % parts == part { try draw(item.element, item.offset, to: site) }
            case "stage":
                registerFonts()
                let part = Int(args[2])!, parts = Int(args[3])!
                for (k, look) in stage.filter(\.film).enumerated() where k % parts == part && (args.count < 5 || args[4...].contains(slug(look.name))) {
                    let preset = Presets.builtIn.first { $0.name == look.name }!
                    try record(CustomPreset(name: look.name, values: preset.values(keeping: StyleValues())), art: cover(look.cover), lyrics: pitch,
                               start: 18, seconds: 8, fps: 30, points: CGSize(width: 1440, height: 900), scale: 1600.0 / 1440, quality: 28, still: 3.4,
                               to: URL(fileURLWithPath: args[1]).appendingPathComponent("\(slug(look.name))-wide"))
                }
            case "cover":
                try NSBitmapImageRep(cgImage: picture(Cover(kind: 0), CGSize(width: 640, height: 640), 2.5)!)
                    .representation(using: .jpeg, properties: [.compressionFactor: 0.75])?.write(to: URL(fileURLWithPath: args[1]))
            case "choir":
                registerFonts()
                let out = URL(fileURLWithPath: args[1]), part = Int(args[2])!, parts = Int(args[3])!
                for (k, entry) in builtIn.enumerated() where k % parts == part {
                    try record(entry.look, art: cover(k), lyrics: pitch, start: 18, seconds: 8, fps: 30, points: CGSize(width: 1120, height: 700),
                               scale: 2 / 7, quality: 16, still: 3.4, to: out.appendingPathComponent(String(format: "%03d", k)))
                }
            case "accept":
                let entry = try accept(String(contentsOfFile: args[1], encoding: .utf8), by: args[2], into: URL(fileURLWithPath: args[3]))
                print(entry.look.name)
            default:
                print("see scripts/gallery.sh")
                return false
            }
            return true
        } catch {
            print(error.localizedDescription)
            return false
        }
    }

    // MARK: Previews

    /// Records the stage at the speed it really runs, from `start` in the song.
    private static func record(_ look: CustomPreset, art: NSImage, lyrics: String, start: Double, seconds: Double, fps: Double,
                               points: CGSize, scale: CGFloat, quality: Int, still: Double, to file: URL) throws {
        var values = look.values
        values.stageClock = false
        values.stageFooter = false
        values.titleCard = false
        Style.shared.v = values
        NowPlaying.shared.pretend(Track(id: "test:\(file.lastPathComponent)", title: "Lanterns", artist: "The Examples", album: "", duration: 200, artworkURL: nil),
                                  LRC.parse(lyrics), at: start - 0.7, playing: true, artwork: art)
        func frame() -> CGImage? { picture(ClipStage(mark: false), points, scale) }
        let begun = Date() + 0.7
        while Date() < begun { _ = frame() }  // settle in: particles and the first beat

        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let ffmpeg = Process(), pipe = Pipe()
        let size = (Int(points.width * scale), Int(points.height * scale))
        ffmpeg.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        // Kept nearly whole while drawing, which has to run on time, and squeezed afterwards.
        let rough = FileManager.default.temporaryDirectory.appendingPathComponent("\(getpid())-\(file.lastPathComponent).mkv")
        defer { try? FileManager.default.removeItem(at: rough) }
        ffmpeg.arguments = ["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "bgra", "-s", "\(size.0)x\(size.1)", "-r", "\(Int(fps))", "-i", "-",
                            "-c:v", "libx264", "-preset", "ultrafast", "-crf", "8", rough.path]
        ffmpeg.standardInput = pipe
        try ffmpeg.run()
        // Encoding waits its turn, so it can't make the drawing late.
        let writer = DispatchQueue(label: "gallery.writer")
        let count = Int(fps * seconds)
        var late = 0, last: CGImage?
        for k in 0..<count {
            let due = begun + Double(k) / fps
            if due > Date() { Thread.sleep(until: due) }
            // A frame that's too late repeats the last one, so the words stay on the beat.
            let behind = due.timeIntervalSinceNow < -1 / fps && last != nil
            if behind { late += 1 }
            guard let image = behind ? last : frame() else { continue }
            last = image
            writer.async {
                var bytes = [UInt8](repeating: 0, count: size.0 * size.1 * 4)
                bytes.withUnsafeMutableBytes { raw in
                    let context = CGContext(data: raw.baseAddress, width: size.0, height: size.1, bitsPerComponent: 8, bytesPerRow: size.0 * 4,
                                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
                    context?.draw(image, in: CGRect(x: 0, y: 0, width: size.0, height: size.1))
                }
                try? pipe.fileHandleForWriting.write(contentsOf: Data(bytes))
            }
            if k == Int(still * fps) {
                try NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.7])?
                    .write(to: file.appendingPathExtension("jpg"))
            }
        }
        writer.sync {}
        try pipe.fileHandleForWriting.close()
        ffmpeg.waitUntilExit()
        guard ffmpeg.terminationStatus == 0 else { throw Refused("ffmpeg couldn't save \(look.name)") }
        let squeeze = Process()
        squeeze.executableURL = ffmpeg.executableURL
        // A key frame every half second, so jumping into the middle is quick.
        squeeze.arguments = ["ffmpeg", "-v", "error", "-y", "-i", rough.path, "-c:v", "libx264", "-preset", "slow", "-g", "\(Int(fps / 2))",
                             "-crf", "\(quality)", "-pix_fmt", "yuv420p", "-movflags", "+faststart", file.appendingPathExtension("mp4").path]
        try squeeze.run()
        squeeze.waitUntilExit()
        guard squeeze.terminationStatus == 0 else { throw Refused("ffmpeg couldn't save \(look.name)") }
        print("\(file.lastPathComponent)\(late > 0 ? " (\(late) of \(count) frames repeated)" : "")")
    }

    /// Three and a half seconds of the look, from the end of one line into the next.
    private static func draw(_ entry: Entry, _ index: Int, to site: URL) throws {
        try record(entry.look, art: cover(index), lyrics: words, start: 12.3, seconds: 3.5, fps: 24, points: CGSize(width: 1120, height: 700), scale: 0.5,
                   quality: 30, still: 1.15, to: site.appendingPathComponent("previews/\(entry.slug)"))
    }

    /// The looks on the home page, with the cover each one wears there: most sing on its Mac, one is only on a card.
    static let stage: [(name: String, cover: Int, film: Bool)] = [
        ("Camcorder", 0, true), ("Northern Lights", 3, true), ("Cut & Paste", 2, true), ("Chrome", 0, true), ("Silk", 2, true), ("Film Roll", 3, true),
        ("Halftone", 1, false),
    ]

    /// The home page's words: four bars at 120 beats a minute, a word to a beat, sung round and round. Every look
    /// sings the same eight seconds, so the page can change look in the middle of a word.
    static let pitch: String = {
        let bars: [[(Double, String)]] = [[(0, "Lock"), (0.5, "your"), (1, "Mac")], [(2, "and"), (2.25, "let"), (2.5, "it"), (3, "sing")],
                                          [(4, "Every"), (4.5, "word"), (5, "lands")], [(6, "right"), (6.25, "on"), (6.5, "the"), (7, "beat")]]
        func stamp(_ t: Double, _ open: String, _ close: String) -> String { String(format: "%@%02d:%05.2f%@", open, Int(t) / 60, t.truncatingRemainder(dividingBy: 60), close) }
        return (0..<3).flatMap { round in
            bars.map { bar in
                let at = 10 + Double(round) * 8
                return stamp(at + bar[0].0, "[", "]") + bar.map { stamp(at + $0.0, "<", ">") + $0.1 }.joined(separator: " ") + " " + stamp(at + bar.last!.0 + 0.8, "<", ">")
            }
        }.joined(separator: "\n")
    }()

    // MARK: Submissions

    struct Refused: LocalizedError {
        let errorDescription: String?
        init(_ reason: String) { errorDescription = reason }
    }

    /// The answers in a filled-in GitHub form, which arrive as "### Question" and then the answer.
    static func answers(_ body: String) -> [String: String] {
        var answers: [String: String] = [:], question: String?
        for line in body.components(separatedBy: .newlines) {
            if line.hasPrefix("### ") { question = String(line.dropFirst(4)); continue }
            if let question, !line.hasPrefix("```") { answers[question, default: ""] += line + "\n" }
        }
        return answers.mapValues { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.value != "_No response_" }
    }

    /// Only the look itself, a name and a sentence are kept, and only if Cadence can read and draw them.
    @discardableResult
    static func accept(_ body: String, by author: String, into folder: URL) throws -> Entry {
        func line(_ text: String, _ most: Int) -> String {
            String(text.components(separatedBy: .controlCharacters).joined(separator: " ").trimmingCharacters(in: .whitespaces).prefix(most))
        }
        let answers = answers(body)
        guard let code = answers["Look code"], let sent = try? LookFile.decode(code: code) else {
            throw Refused("The look code is missing or damaged. In Cadence, use Settings › Send This Look to the Website… to fill it in.")
        }
        let name = line(answers["Name"] ?? sent.name, 40), about = line(answers["Describe it"] ?? "", 80)
        guard !slug(name).isEmpty else { throw Refused("The look needs a name with some letters or numbers.") }
        guard author.range(of: #"^[A-Za-z0-9-]{1,39}(\[bot\])?$"#, options: .regularExpression) != nil else { throw Refused("That isn't a GitHub name.") }
        let others = builtIn + community(folder)
        guard !others.contains(where: { $0.slug == slug(name) }) else { throw Refused("There's already a look called “\(name)”. Please pick another name.") }
        if let same = others.first(where: { $0.look.values == sent.values }) { throw Refused("This is the same as “\(same.look.name)”.") }
        guard StyleValues.layouts.contains(where: { $0.0 == sent.values.stageLayout }),
              StyleValues.wallpapers.contains(sent.values.stageBackground)
                || ["aurora", "album", "gradient", "custom", "black"].contains(sent.values.stageBackground) else {
            throw Refused("This look uses a background or lyric style that Cadence doesn't have.")
        }
        let look = CustomPreset(name: name, values: sent.values)
        var file = try JSONSerialization.jsonObject(with: LookFile.encode(look)) as! [String: Any]
        file["about"] = about
        file["by"] = author
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: file, options: [.prettyPrinted, .sortedKeys])
            .write(to: folder.appendingPathComponent("\(slug(name)).\(LookFile.fileExtension)"))
        return Entry(look: look, about: about, group: "From the Community", by: author)
    }
}
