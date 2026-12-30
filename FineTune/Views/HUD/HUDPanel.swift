// FineTune/Views/HUD/HUDPanel.swift
import AppKit

/// The HUD's panel. It never takes keyboard focus.
final class HUDPanel: NSPanel {
    /// Draws Liquid Glass as it looks in a focused window: bright rim, refraction at the edges.
    ///
    /// macOS draws glass flat and blurred in any window without keyboard focus, and a volume HUD
    /// must not take focus. No public API overrides that (`materialActiveAppearance`,
    /// `appearsActive` and overriding `isKeyWindow` have no effect on glass).
    var drawsActiveGlass = false

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Overrides the UNDOCUMENTED AppKit method `_hasActiveAppearance`, on this panel only. It
    /// affects drawing, not focus. A macOS update may rename or stop using it. AppKit then never
    /// calls this, and the HUD still shows, with flat glass.
    @objc(_hasActiveAppearance)
    func hudHasActiveAppearance() -> Bool { drawsActiveGlass }
}
