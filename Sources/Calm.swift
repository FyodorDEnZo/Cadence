import AppKit
import SwiftUI

// MARK: - Reduce Motion

extension StyleValues {
    /// Backgrounds that only drift gently once `motion` is low. The others fly, spin or cut whatever the setting.
    private static let gentle: Set<String> = ["motion", "mono", "cover", "duotone", "polaroid", "cinema", "dreamblur",
                                              "aurora", "album", "gradient", "custom", "black"]
    private static let gentleLayouts: Set<String> = ["stack", "lines", "same", "softblur", "afterglow"]

    /// The same look without the big movement: no zooms, shakes, flashes, flying scenes or spinning type.
    var calm: StyleValues {
        var v = self
        v.motion = min(motion, 0.12)
        v.stageDrift = false
        v.beatZoom = false
        v.rgbSplit = false
        v.vhs = false
        v.lightBeams = false
        v.lightLeaks = false
        v.particles = "none"
        v.keywordBursts = false
        v.titleCard = false
        v.edgeStyle = "rim"
        v.edgeBeat = false
        v.wordStyle = "fade"
        v.transition = "fade"
        v.bounce = 0
        if !Self.gentle.contains(stageBackground) { v.stageBackground = "motion" }
        if !Self.gentleLayouts.contains(stageLayout) { v.stageLayout = "lines" }
        if !Self.gentleLayouts.contains(secondLayout) { v.secondLayout = "lines" }
        if !Self.gentleLayouts.contains(desktopLayout) { v.desktopLayout = "lines" }
        return v
    }
}

/// Follows the Mac's Reduce Motion setting (System Settings › Accessibility › Display), unless told not to.
final class CalmMotion: ObservableObject {
    static let shared = CalmMotion()
    static let followKey = "followReduceMotion"

    @Published private(set) var on = false

    private init() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.update()
        }
        update()
    }

    func update() {
        let follow = UserDefaults.standard.object(forKey: Self.followKey) as? Bool ?? true
        let wanted = follow && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard wanted != on else { return }
        on = wanted
        // Every stage view watches the style, so this redraws them all.
        Style.shared.objectWillChange.send()
    }
}

extension Style {
    /// What the stage and desktop lyrics draw: your look, or its calm version with Reduce Motion on.
    /// Settings and presets always work on `v`.
    var shown: StyleValues { CalmMotion.shared.on ? v.calm : v }
}
