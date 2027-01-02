import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Sharing looks

/// A look as a small file a friend can open: its name and its settings, and nothing about your Mac or your songs.
enum LookFile {
    static let fileExtension = "cadencelook"
    static let type = UTType(exportedAs: "local.cadence.look", conformingTo: .json)
    private static let maxBytes = 200_000

    enum Problem: LocalizedError {
        case unreadable, newer

        var errorDescription: String? {
            switch self {
            case .unreadable: return "This isn't a Cadence look, or the file is damaged."
            case .newer: return "This look was made with a newer version of Cadence. Update Cadence to use it."
            }
        }
    }

    static func encode(_ preset: CustomPreset) throws -> Data {
        // Everything that isn't the look itself goes back to the defaults before it leaves the Mac.
        let values = preset.values.keepingSystemSettings(from: StyleValues())
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let json = try JSONSerialization.jsonObject(with: encoder.encode(values))
        return try JSONSerialization.data(withJSONObject: ["cadenceLook": 1, "name": preset.name, "values": json],
                                          options: [.prettyPrinted, .sortedKeys])
    }

    static func decode(_ data: Data) throws -> CustomPreset {
        guard data.count <= maxBytes, let file = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = file["cadenceLook"] as? Int, let values = file["values"] as? [String: Any] else { throw Problem.unreadable }
        guard version <= 1 else { throw Problem.newer }
        guard let look = StyleValues.overDefaults(values) else { throw Problem.unreadable }
        let name = (file["name"] as? String ?? "").components(separatedBy: .controlCharacters).joined()
            .trimmingCharacters(in: .whitespaces)
        return CustomPreset(name: name.isEmpty ? "Shared Look" : String(name.prefix(40)),
                            values: look.withoutRetiredBackground().keepingSystemSettings(from: StyleValues()).inRange)
    }

    /// A name nothing else uses: "Dusk", then "Dusk 2", "Dusk 3"…
    static func freeName(_ name: String, taken: Set<String>) -> String {
        guard taken.contains(name) else { return name }
        return (2...).lazy.map { "\(name) \($0)" }.first { !taken.contains($0) }!
    }

    static var taken: Set<String> { Set(Presets.builtIn.map(\.name) + PresetStore.shared.custom.map(\.name)) }

    static func export(_ preset: CustomPreset) {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.nameFieldStringValue = preset.name.replacingOccurrences(of: "/", with: "-") + "." + fileExtension
        panel.message = "Anyone with Cadence can open this file to get your look."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try encode(preset).write(to: url, options: .atomic) } catch { explain(error) }
    }

    static func pick() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [type, .json]
        panel.message = "Choose a .\(fileExtension) file"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        open(url)
    }

    /// Asks before adding anything, since a file can arrive from anywhere.
    static func open(_ url: URL) {
        NSApp.activate(ignoringOtherApps: true)
        do {
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= maxBytes else { throw Problem.unreadable }
            let look = try decode(Data(contentsOf: url))
            let name = freeName(look.name, taken: taken)
            let alert = NSAlert()
            alert.messageText = "Add “\(name)” to your presets?"
            alert.informativeText = "It changes how the lyrics look, and nothing else. Your own settings stay as they are."
            alert.addButton(withTitle: "Add and Use")
            alert.addButton(withTitle: "Add")
            alert.addButton(withTitle: "Cancel")
            let answer = alert.runModal()
            guard answer != .alertThirdButtonReturn else { return }
            PresetStore.shared.save(name, look.values)
            if answer == .alertFirstButtonReturn { Style.shared.v = look.values(keeping: Style.shared.v) }
            Log.write("added a shared look")
        } catch {
            explain(error)
        }
    }

    private static func explain(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "That look couldn't be used"
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}

extension StyleValues {
    /// Numbers from a shared file held to what Settings allows, so a bad one can't freeze the lock screen.
    var inRange: StyleValues {
        func hold(_ value: Double, _ range: ClosedRange<Double>) -> Double { min(max(value, range.lowerBound), range.upperBound) }
        var v = self
        v.tracking = hold(tracking, -10...40)
        v.lineSpacing = hold(lineSpacing, 0...80)
        v.unsungOpacity = hold(unsungOpacity, 0...1)
        v.glow = hold(glow, 0...1)
        v.bounce = hold(bounce, 0...1)
        v.linesShown = min(max(linesShown, 1), 9)
        v.stageFontSize = hold(stageFontSize, 40...320)
        v.backgroundDarkness = hold(backgroundDarkness, 0...1)
        v.motion = hold(motion, 0...1)
        return v
    }
}

extension Presets {
    /// Presets whose name, description or group has every word typed, best matches (by name) first.
    static func search(_ query: String, in sections: [(name: String, symbol: String, items: [Item])],
                       blurbs: [String: String]) -> [Item] {
        func plain(_ text: String) -> String { text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
        let words = plain(query).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        var seen: Set<String> = []
        var byName: [Item] = [], others: [Item] = []
        // Favourites repeat presets from the other groups; each is listed once.
        for section in sections {
            for item in section.items where !seen.contains(item.name) {
                let name = plain(item.name)
                let all = [name, plain(blurbs[item.name] ?? ""), plain(section.name)].joined(separator: " ")
                if words.allSatisfy(name.contains) {
                    byName.append(item)
                } else if words.allSatisfy(all.contains) {
                    others.append(item)
                } else {
                    continue
                }
                seen.insert(item.name)
            }
        }
        return byName + others
    }
}

// MARK: - Links

/// cadence:// links, for Shortcuts ("Open URL"), Stream Deck, scripts and bookmarks. They only do what the menu does.
enum CadenceLink: String, CaseIterable {
    case preview, pause, nextLook = "next-look", previousLook = "previous-look", card, lyrics, settings

    init?(_ url: URL) {
        guard url.scheme?.lowercased() == "cadence", let action = url.host?.lowercased() else { return nil }
        self.init(rawValue: action)
    }
}
