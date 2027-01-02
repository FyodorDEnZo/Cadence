import AppKit
import SwiftUI

// The website's looks page: its list of looks, and a short moving preview of each, drawn by Cadence itself with
// made-up words and artwork. Run with scripts/gallery.sh.

func registerFonts() {
    for font in (try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: "Fonts"), includingPropertiesForKeys: nil)) ?? []
    where font.pathExtension == "ttf" { CTFontManagerRegisterFontsForURL(font as CFURL, .process, nil) }
}

/// Made-up album covers, in a few colours so a page of looks isn't all one.
@MainActor func cover(_ kind: Int = 0) -> NSImage {
    let palettes = [["#FF6A3D", "#7A1FA2", "#10204F", "#FFE3A8", "#17102E", "#2A1B4A"],
                    ["#3DD6FF", "#2456C9", "#0B1440", "#F4FBFF", "#0A1230", "#15245C"],
                    ["#FFB3C7", "#E0457B", "#4A1237", "#FFF0D6", "#2B0B24", "#54183F"],
                    ["#C8F06A", "#1F9E7A", "#0C2F38", "#FFF6B8", "#081F25", "#12424A"]]
    let c = palettes[kind % palettes.count].map { Color(hex: $0) }
    let renderer = ImageRenderer(content: ZStack {
        LinearGradient(colors: [c[0], c[1], c[2]], startPoint: .topLeading, endPoint: .bottomTrailing)
        Circle().fill(c[3]).frame(width: 250).offset(x: 90, y: -110)
        Ellipse().fill(c[4]).frame(width: 300, height: 420).offset(x: -60, y: 190)
        Circle().fill(c[5]).frame(width: 170).offset(x: -60, y: -40)
    }.frame(width: 640, height: 640))
    return renderer.nsImage!
}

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

    static let fps = 24.0, seconds = 3.5
    private static let points = CGSize(width: 1120, height: 700)

    /// Three and a half seconds of the look, from the end of one line into the next, drawn at the speed it really runs.
    private static func draw(_ entry: Entry, _ index: Int, to site: URL) throws {
        var values = entry.look.values
        values.stageClock = false
        values.stageFooter = false
        values.titleCard = false
        Style.shared.v = values
        NowPlaying.shared.pretend(Track(id: "test:\(entry.slug)", title: "Lanterns", artist: "The Examples", album: "", duration: 200, artworkURL: nil),
                                  LRC.parse(words), at: 11.6, playing: true, artwork: cover(index))
        func frame() -> CGImage? { picture(ClipStage(mark: false), points, 0.5) }
        let lead = Date()
        while Date().timeIntervalSince(lead) < 0.7 { _ = frame() }  // settle in: particles and the first beat

        let out = site.appendingPathComponent("previews")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let ffmpeg = Process(), pipe = Pipe()
        let size = (Int(points.width / 2), Int(points.height / 2))
        ffmpeg.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        ffmpeg.arguments = ["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "bgra", "-s", "\(size.0)x\(size.1)", "-r", "\(Int(fps))", "-i", "-",
                            "-an", "-c:v", "libx264", "-preset", "slower", "-crf", "31", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
                            out.appendingPathComponent(entry.slug + ".mp4").path]
        ffmpeg.standardInput = pipe
        try ffmpeg.run()
        var bytes = [UInt8](repeating: 0, count: size.0 * size.1 * 4)
        let begun = Date(), count = Int(fps * seconds)
        var late = 0
        for k in 0..<count {
            let due = begun + Double(k) / fps
            if due > Date() { Thread.sleep(until: due) } else if due.timeIntervalSinceNow < -0.1 { late += 1 }
            guard let image = frame() else { continue }
            bytes.withUnsafeMutableBytes { raw in
                let context = CGContext(data: raw.baseAddress, width: size.0, height: size.1, bitsPerComponent: 8, bytesPerRow: size.0 * 4,
                                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
                context?.draw(image, in: CGRect(x: 0, y: 0, width: size.0, height: size.1))
            }
            try pipe.fileHandleForWriting.write(contentsOf: Data(bytes))
            if k == count / 3 {
                try NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.6])?
                    .write(to: out.appendingPathComponent(entry.slug + ".jpg"))
            }
        }
        try pipe.fileHandleForWriting.close()
        ffmpeg.waitUntilExit()
        guard ffmpeg.terminationStatus == 0 else { throw Refused("ffmpeg couldn't save \(entry.look.name)") }
        print("\(entry.look.name)\(late > 0 ? " (\(late) frames late)" : "")")
    }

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
