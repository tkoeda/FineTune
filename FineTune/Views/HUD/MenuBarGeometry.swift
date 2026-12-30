// FineTune/Views/HUD/MenuBarGeometry.swift
import AppKit

/// Where the menu bar and FineTune's icon are, for placing the Golden Gate HUD.
@MainActor
enum MenuBarGeometry {
    /// Bottom edge of the menu bar on `screen`, or `nil` while it is hidden
    /// (auto-hide, or a full-screen Space).
    static func menuBarBottom(on screen: NSScreen) -> CGFloat? {
        // Window bounds use a top-left origin on the primary display.
        guard let primaryHeight = NSScreen.screens.first?.frame.height,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        let bars = windows.compactMap { info -> CGRect? in
            guard info[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.mainMenuWindow)),
                  info[kCGWindowOwnerName as String] as? String == "Window Server",
                  let bounds = info[kCGWindowBounds as String] as? [String: Any]
            else { return nil }
            return CGRect(dictionaryRepresentation: bounds as CFDictionary)
        }
        return menuBarBottom(screenFrame: screen.frame, primaryHeight: primaryHeight, barBounds: bars)
    }

    /// A hidden menu bar stays in the window list or is parked above the screen, so only a bar
    /// sitting exactly on the screen's top edge counts.
    static func menuBarBottom(screenFrame: CGRect, primaryHeight: CGFloat, barBounds: [CGRect]) -> CGFloat? {
        let screenTop = primaryHeight - screenFrame.maxY
        let bar = barBounds.first {
            abs($0.minY - screenTop) < 1 && abs($0.minX - screenFrame.minX) < 1 && abs($0.width - screenFrame.width) < 1
        }
        return bar.map { screenFrame.maxY - $0.height }
    }

    /// Horizontal centre of FineTune's menu bar icon on `screen`. Status items are laid out from
    /// the right edge, so a position known for one display carries over to the others.
    static func iconMidX(on screen: NSScreen, statusItemWindow window: NSWindow?) -> CGFloat? {
        guard let window, let home = window.screen else { return nil }
        return iconMidX(targetFrame: screen.frame, iconFrame: window.frame, iconScreenFrame: home.frame)
    }

    static func iconMidX(targetFrame: CGRect, iconFrame: CGRect, iconScreenFrame: CGRect) -> CGFloat? {
        // Items the system is not showing are parked at the screen's left edge.
        guard iconFrame.width > 0, iconFrame.minX > iconScreenFrame.minX else { return nil }
        return targetFrame.maxX - (iconScreenFrame.maxX - iconFrame.midX)
    }
}
