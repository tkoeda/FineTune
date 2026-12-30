// FineTuneTests/HUDWindowControllerTests.swift
// Tests for HUDWindowController: position math, hide-timer reset semantics,
// style-specific hide delay, and popup-guard behavior.
//
// NSPanel/NSScreen creation is avoided — position math is tested via the pure
// static method, and timer behavior is tested via the hideDelayOverride hook.

import Testing
import Foundation
import AppKit
@testable import FineTune

@Suite("HUDWindowController — computePosition()")
@MainActor
struct HUDWindowControllerPositionTests {

    private let screen = NSRect(x: 0, y: 23, width: 1440, height: 877)  // typical macOS visible frame

    // MARK: - Tahoe style

    @Test("Tahoe style places HUD at top-right, inset 8pt from edges (AC #16)")
    func tahoeTopRight() {
        let size = NSSize(width: 300, height: 72)
        let pt = HUDWindowController.computePosition(
            style: .tahoe,
            size: size,
            visibleFrame: screen,
            suppressionDegraded: false
        )
        let expectedX = screen.maxX - size.width - 8
        let expectedY = screen.maxY - size.height - 8
        #expect(pt.x == expectedX)
        #expect(pt.y == expectedY)
    }

    @Test("Tahoe style shifts to upper-left quarter when suppressionDegraded (AC #15 formula)")
    func tahoeSuppressionDegraded() {
        let size = NSSize(width: 300, height: 72)
        let pt = HUDWindowController.computePosition(
            style: .tahoe,
            size: size,
            visibleFrame: screen,
            suppressionDegraded: true
        )
        let expectedX = screen.minX + screen.width * 0.25 - size.width / 2
        let expectedY = screen.maxY - size.height - 8
        #expect(pt.x == expectedX)
        #expect(pt.y == expectedY)
    }

    @Test("B12 position formula holds across varying visibleFrame widths")
    func tahoeSuppressionDegradedFormulaHolds() {
        // AC #15 worked example: vf.width = 1440 → x = 360 − 150 = 210.
        let size = NSSize(width: 300, height: 72)
        let frames: [NSRect] = [
            NSRect(x: 0, y: 23, width: 1440, height: 877),
            NSRect(x: 0, y: 23, width: 1920, height: 1057),
            NSRect(x: 0, y: 23, width: 2560, height: 1417)
        ]
        for vf in frames {
            let pt = HUDWindowController.computePosition(
                style: .tahoe,
                size: size,
                visibleFrame: vf,
                suppressionDegraded: true
            )
            #expect(pt.x == vf.minX + vf.width * 0.25 - size.width / 2)
            #expect(pt.y == vf.maxY - size.height - 8)
        }
    }

    // MARK: - Classic style

    @Test("Classic style centers horizontally, 140pt above screen bottom")
    func classicCenterBottom() {
        let size = NSSize(width: 200, height: 200)
        let pt = HUDWindowController.computePosition(
            style: .classic,
            size: size,
            visibleFrame: screen,
            suppressionDegraded: false
        )
        let expectedX = screen.midX - size.width / 2
        let expectedY = screen.minY + 140
        #expect(pt.x == expectedX)
        #expect(pt.y == expectedY)
    }

    @Test("Classic style position is unchanged when suppressionDegraded")
    func classicSuppressionDegradedUnchanged() {
        let size = NSSize(width: 200, height: 200)
        let normal = HUDWindowController.computePosition(
            style: .classic,
            size: size,
            visibleFrame: screen,
            suppressionDegraded: false
        )
        let degraded = HUDWindowController.computePosition(
            style: .classic,
            size: size,
            visibleFrame: screen,
            suppressionDegraded: true
        )
        #expect(normal == degraded)
    }

    // MARK: - Edge cases

    @Test("Tahoe with zero-size HUD lands at top-right corner minus 8pt")
    func tahoeZeroSize() {
        let size = NSSize.zero
        let pt = HUDWindowController.computePosition(
            style: .tahoe,
            size: size,
            visibleFrame: screen,
            suppressionDegraded: false
        )
        #expect(pt.x == screen.maxX - 8)
        #expect(pt.y == screen.maxY - 8)
    }
}

// MARK: - Golden Gate placement

@Suite("HUDWindowController — Golden Gate placement")
@MainActor
struct GoldenGatePlacementTests {
    private let visible = NSRect(x: 0, y: 0, width: 1920, height: 1050)  // 1080 minus a 30pt menu bar
    private let pill = GoldenGateStyleHUD.pillSize

    private func origin(_ anchor: HUDWindowController.GoldenGateAnchor, degraded: Bool = false) -> NSPoint {
        HUDWindowController.computePosition(
            style: .goldenGate, size: pill, visibleFrame: visible,
            suppressionDegraded: degraded, goldenGateAnchor: anchor
        )
    }

    @Test("Centred under the menu bar icon, 10pt below the menu bar")
    func underIcon() {
        #expect(origin(.menuBarIcon(midX: 1300)) == NSPoint(x: 1146, y: 974))
    }

    @Test("Stays 8pt inside the screen when the icon is near an edge", arguments: zip([CGFloat(1910), 5], [CGFloat(1605), 8]))
    func clampedToScreen(iconMidX: CGFloat, expectedX: CGFloat) {
        #expect(origin(.menuBarIcon(midX: iconMidX)).x == expectedX)
    }

    @Test("Top centre when there is no menu bar, top right when the icon is unknown")
    func fallbacks() {
        #expect(origin(.topCenter).x == CGFloat(806))
        #expect(origin(.topRight).x == CGFloat(1605))
    }

    @Test("Hangs from the icon only under a permanent menu bar, not one revealed from auto-hide")
    func anchorForMenuBar() {
        func anchor(_ bottom: CGFloat?, _ top: CGFloat, _ icon: CGFloat? = 1300) -> HUDWindowController.GoldenGateAnchor {
            HUDWindowController.goldenGateAnchor(menuBarBottom: bottom, visibleFrameTop: top, iconMidX: icon)
        }
        #expect(anchor(1050, 1050) == .menuBarIcon(midX: 1300))
        #expect(anchor(1050, 1050, nil) == .topRight)
        #expect(anchor(1050, 1080) == .topCenter)
        #expect(anchor(nil, 1080) == .topCenter)
    }

    @Test("Moves clear of the native HUD when suppression is degraded")
    func degraded() {
        #expect(origin(.menuBarIcon(midX: 1300), degraded: true).x == CGFloat(326))
        #expect(origin(.topCenter, degraded: true).x == CGFloat(326))
    }

    // MARK: Menu bar geometry (a main display with a second one to its lower left)

    private let main = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    private let second = CGRect(x: -1440, y: -600, width: 1440, height: 900)

    @Test("A menu bar on the screen's top edge is visible")
    func menuBarVisible() {
        let bars = [CGRect(x: 0, y: 0, width: 1920, height: 30), CGRect(x: -1440, y: 780, width: 1440, height: 38)]
        #expect(MenuBarGeometry.menuBarBottom(screenFrame: main, primaryHeight: 1080, barBounds: bars) == 1050)
        #expect(MenuBarGeometry.menuBarBottom(screenFrame: second, primaryHeight: 1080, barBounds: bars) == 262)
    }

    @Test("An auto-hidden menu bar, parked above the screen, is not visible")
    func menuBarHidden() {
        let bars = [CGRect(x: 0, y: -30, width: 1920, height: 30), CGRect(x: -1440, y: 742, width: 1440, height: 38)]
        #expect(MenuBarGeometry.menuBarBottom(screenFrame: main, primaryHeight: 1080, barBounds: bars) == nil)
        #expect(MenuBarGeometry.menuBarBottom(screenFrame: second, primaryHeight: 1080, barBounds: bars) == nil)
    }

    @Test("Icon position carries to another display from the right edge")
    func iconOnOtherDisplay() {
        let icon = CGRect(x: -600, y: 262, width: 24, height: 38)
        #expect(MenuBarGeometry.iconMidX(targetFrame: main, iconFrame: icon, iconScreenFrame: second) == CGFloat(1332))
        #expect(MenuBarGeometry.iconMidX(targetFrame: second, iconFrame: icon, iconScreenFrame: second) == CGFloat(-588))
    }

    @Test("A status item parked at the left edge is ignored")
    func parkedIcon() {
        let parked = CGRect(x: -1440, y: 262, width: 24, height: 38)
        #expect(MenuBarGeometry.iconMidX(targetFrame: main, iconFrame: parked, iconScreenFrame: second) == nil)
    }
}

// MARK: - Hide timer + style-specific delay

@Suite("HUDWindowController — hide timer + per-style delay")
@MainActor
struct HUDWindowControllerTimerTests {

    private func makeController(popupVisible: Bool = false, style: HUDStyle = .tahoe) -> HUDWindowController {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        let settings = SettingsManager(directory: tempDir)
        settings.appSettings.hudStyle = style
        let status = MediaKeyStatus()
        let popup = PopupVisibilityService()
        popup.isVisible = popupVisible
        let hud = HUDWindowController(settingsManager: settings, mediaKeyStatus: status, popupVisibility: popup)
        // Stub out frame to avoid real NSScreen in tests.
        hud.frameProvider = { NSRect(x: 0, y: 23, width: 1440, height: 877) }
        return hud
    }

    @Test("showCallCount increments on each show()")
    func showCallCountIncrements() {
        let hud = makeController()
        #expect(hud.showCallCount == 0)
        hud.show(sliderFraction: 0.5, mute: false, deviceName: "")
        #expect(hud.showCallCount == 1)
        hud.show(sliderFraction: 0.6, mute: false, deviceName: "")
        #expect(hud.showCallCount == 2)
    }

    @Test("showCallCount increments even when the show is guard-skipped (counter tracks attempts)")
    func showCallCountTracksAttempts() {
        // showCallCount is incremented before the popup guard, so
        // it records every attempt regardless of whether the panel is actually shown.
        let hud = makeController()
        hud.show(sliderFraction: 0.5, mute: false, deviceName: "")
        hud.show(sliderFraction: 0.5, mute: false, deviceName: "")
        #expect(hud.showCallCount == 2)
    }

    @Test("Two rapid show() calls result in exactly two increments")
    func twoRapidShowsIncrementTwice() {
        let hud = makeController()
        hud.show(sliderFraction: 0.3, mute: false, deviceName: "")
        hud.show(sliderFraction: 0.4, mute: true, deviceName: "")
        #expect(hud.showCallCount == 2)
    }

    // MARK: - Per-style hide delay (AC #17)

    @Test("hideDelay is 1100 ms for every style")
    func hideDelayIs1100msForEveryStyle() {
        let hud = makeController()
        #expect(hud.hideDelay(for: .goldenGate) == .milliseconds(1100))
        #expect(hud.hideDelay(for: .tahoe) == .milliseconds(1100))
        #expect(hud.hideDelay(for: .classic) == .milliseconds(1100))
    }

    @Test("hideDelayOverride applies uniformly to both styles")
    func hideDelayOverrideApplies() {
        let hud = makeController()
        hud.hideDelayOverride = .milliseconds(250)
        #expect(hud.hideDelay(for: .tahoe) == .milliseconds(250))
        #expect(hud.hideDelay(for: .classic) == .milliseconds(250))
    }

    // MARK: - Popup-visibility guard (AC #23)

    @Test("popupGuardSuppressesShow: popup visible ⇒ show() does not update panel")
    func popupGuardSuppressesShow() {
        let hud = makeController(popupVisible: true)
        hud.show(sliderFraction: 0.5, mute: false, deviceName: "Test Device")
        // Attempt is counted, but panel was not updated.
        #expect(hud.showCallCount == 1)
        #expect(hud.showDidUpdatePanel == false)
    }

    @Test("Popup hidden ⇒ show() updates panel")
    func popupHiddenShowUpdatesPanel() {
        let hud = makeController(popupVisible: false)
        hud.show(sliderFraction: 0.5, mute: false, deviceName: "Test Device")
        #expect(hud.showCallCount == 1)
        #expect(hud.showDidUpdatePanel == true)
    }

    // MARK: - Visibility over other windows

    private var visiblePanels: [NSPanel] {
        NSApp.windows.compactMap { $0 as? NSPanel }.filter { $0.isVisible && $0.level == .screenSaver }
    }

    @Test("HUD shows over a screen-sized window, in every style", arguments: HUDStyle.allCases)
    func showsOverScreenSizedWindow(style: HUDStyle) throws {
        let screen = try #require(NSScreen.main ?? NSScreen.screens.first)
        // An invisible stand-in for a maximized window with the menu bar auto-hidden.
        let maximized = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        maximized.isReleasedWhenClosed = false
        maximized.alphaValue = 0
        maximized.ignoresMouseEvents = true
        maximized.orderFrontRegardless()
        defer { maximized.close() }

        let hud = makeController(style: style)
        defer { hud.shutdown() }
        hud.show(sliderFraction: 0.5, mute: false, deviceName: "Test Device")

        #expect(hud.showDidUpdatePanel)
        let panel = try #require(visiblePanels.last)
        #expect(panel.level.rawValue > maximized.level.rawValue)
        #expect(panel.collectionBehavior.isSuperset(of: [.canJoinAllSpaces, .fullScreenAuxiliary]))
        // AppKit's own zoom would run on top of the HUD's animation.
        #expect(panel.animationBehavior == .none)
    }

    @Test("Only Golden Gate draws active glass, and no style can take keyboard focus", arguments: HUDStyle.allCases)
    func activeGlassWithoutFocus(style: HUDStyle) throws {
        let hud = makeController(style: style)
        defer { hud.shutdown() }
        hud.show(sliderFraction: 0.5, mute: false, deviceName: "Test Device")

        let panel = try #require(visiblePanels.last as? HUDPanel)
        #expect(panel.hudHasActiveAppearance() == (style == .goldenGate))
        #expect(!panel.canBecomeKey)
        #expect(!panel.canBecomeMain)
        panel.makeKey()
        #expect(!panel.isKeyWindow)
    }

    @Test("Pointer tracking works without keyboard focus and drives the knob")
    func pointerTracking() throws {
        let hud = makeController(style: .goldenGate)
        defer { hud.shutdown() }
        hud.show(sliderFraction: 0.5, mute: false, deviceName: "")
        let panel = try #require(visiblePanels.last)
        let content = try #require(panel.contentView)
        content.layoutSubtreeIfNeeded()

        func areas(in view: NSView) -> [NSTrackingArea] {
            view.trackingAreas + view.subviews.flatMap { areas(in: $0) }
        }
        let area = try #require(areas(in: content).first {
            $0.options.contains([.activeAlways, .mouseEnteredAndExited])
        })
        let responder = try #require(area.owner as? NSResponder)
        for (type, expected) in [(NSEvent.EventType.mouseEntered, true), (.mouseExited, false)] {
            let event = try #require(NSEvent.enterExitEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                context: nil, eventNumber: 0, trackingNumber: 0, userData: nil
            ))
            if expected { responder.mouseEntered(with: event) } else { responder.mouseExited(with: event) }
            #expect(hud.goldenGateModel.isPointerInside == expected)
            #expect(!panel.isKeyWindow)
        }
    }

    @Test("AppKit still has the undocumented method behind the active glass; without it the HUD goes flat")
    func activeGlassHookExists() {
        #expect(NSPanel.instancesRespond(to: NSSelectorFromString("_hasActiveAppearance")))
    }

    @Test("Golden Gate leaves the screen after hiding, but not if shown again mid-fade")
    func goldenGateHideAndReshow() async throws {
        let hud = makeController(style: .goldenGate)
        hud.hideDelayOverride = .seconds(30)
        defer { hud.shutdown() }
        hud.show(sliderFraction: 0.5, mute: false, deviceName: "")
        let panel = try #require(visiblePanels.last)

        hud.hide()
        try await Task.sleep(for: .milliseconds(100))
        hud.show(sliderFraction: 0.6, mute: false, deviceName: "")
        try await Task.sleep(for: .milliseconds(900))
        #expect(panel.isVisible)

        hud.hide()
        let deadline = ContinuousClock.now + .seconds(3)
        while panel.isVisible, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(!panel.isVisible)
    }
}
