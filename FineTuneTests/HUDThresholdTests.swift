// FineTuneTests/HUDThresholdTests.swift
// Verifies wave-icon glyph selection mirrors what the user sees on the bar/label
// (displayed integer percent), not internal float thresholds.

import Testing
import SwiftUI
@testable import FineTune

@Suite("HUD wave-icon thresholds use displayed-percent semantics")
struct HUDThresholdTests {
    @Test("Tahoe icon: 0% → speaker.fill (muted glyph)")
    func tahoeZeroPercent() {
        let hud = TahoeStyleHUD(sliderFraction: 0, mute: false, deviceName: "Test")
        #expect(hud.waveIconNameForTest == "speaker.fill")
    }

    @Test("Tahoe icon: 33% → wave.1")
    func tahoeLow() {
        let hud = TahoeStyleHUD(sliderFraction: 0.33, mute: false, deviceName: "Test")
        #expect(hud.waveIconNameForTest == "speaker.wave.1.fill")
    }

    @Test("Tahoe icon: 50% → wave.2")
    func tahoeMid() {
        let hud = TahoeStyleHUD(sliderFraction: 0.50, mute: false, deviceName: "Test")
        #expect(hud.waveIconNameForTest == "speaker.wave.2.fill")
    }

    @Test("Tahoe icon: 67% → wave.3")
    func tahoeHigh() {
        let hud = TahoeStyleHUD(sliderFraction: 0.67, mute: false, deviceName: "Test")
        #expect(hud.waveIconNameForTest == "speaker.wave.3.fill")
    }

    @Test("Tahoe icon: 100% → wave.3")
    func tahoeMax() {
        let hud = TahoeStyleHUD(sliderFraction: 1.0, mute: false, deviceName: "Test")
        #expect(hud.waveIconNameForTest == "speaker.wave.3.fill")
    }

    @Test("Classic icon: 0% → speaker.fill")
    func classicZeroPercent() {
        let hud = ClassicStyleHUD(sliderFraction: 0, mute: false)
        #expect(hud.waveIconNameForTest == "speaker.fill")
    }

    @Test("Classic icon: 33% → wave.1")
    func classicLow() {
        let hud = ClassicStyleHUD(sliderFraction: 0.33, mute: false)
        #expect(hud.waveIconNameForTest == "speaker.wave.1.fill")
    }

    // macOS shows one wave at 5 of 16 and two at 7 and 8 of 16.
    @Test("Golden Gate icon follows the level and shows the slash when muted or silent", arguments: zip(
        [0, 1, 5, 7, 8, 12, 16],
        ["speaker.slash", "speaker.wave.1", "speaker.wave.1", "speaker.wave.2", "speaker.wave.2", "speaker.wave.3", "speaker.wave.3"]
    ))
    func goldenGateIcon(sixteenths: Int, expected: String) {
        let fraction = Double(sixteenths) / 16
        #expect(GoldenGateStyleHUD.symbolName(sliderFraction: fraction, mute: false) == expected + ".fill")
        #expect(GoldenGateStyleHUD.symbolName(sliderFraction: fraction, mute: true) == "speaker.slash.fill")
    }

    @Test("Golden Gate icons all exist as SF Symbols", arguments: [
        "speaker.slash", "speaker.wave.1", "speaker.wave.2", "speaker.wave.3"
    ])
    func goldenGateSymbolsExist(name: String) {
        #expect(NSImage(systemSymbolName: name + ".fill", accessibilityDescription: nil) != nil)
    }

    @Test("The bar glides from the last level on appear only for a change of about one key press")
    func goldenGateGlideOnAppear() {
        #expect(GoldenGateStyleHUD.glidesOnAppear(from: 4.0 / 16, to: 5.0 / 16))
        #expect(GoldenGateStyleHUD.glidesOnAppear(from: 5.0 / 16, to: 4.0 / 16))
        #expect(!GoldenGateStyleHUD.glidesOnAppear(from: 0, to: 0.5))
    }

    @Test("The segmented bar fills in proportion")
    func goldenGateSegmentedBar() {
        #expect(GoldenGateStyleHUD.fillEnd(sliderFraction: 0.5, hasKnob: false) == 107)
        #expect(GoldenGateStyleHUD.fillEnd(sliderFraction: 1.2, hasKnob: false) == 214)
    }

    @Test("The knob stays inside the bar's ends, and drags map to its middle")
    func goldenGateSmoothBar() {
        for (fraction, x) in zip([0, 0.5, 1], [CGFloat(9), 107, 205]) {
            #expect(GoldenGateStyleHUD.fillEnd(sliderFraction: fraction, hasKnob: true) == x)
            #expect(GoldenGateStyleHUD.fraction(atBarX: x) == fraction)
        }
        #expect(GoldenGateStyleHUD.fraction(atBarX: -20) == 0)
        #expect(GoldenGateStyleHUD.fraction(atBarX: 500) == 1)
    }

    @Test("The bar is empty, with no knob, when muted or at zero")
    func goldenGateEmptyBar() {
        #expect(GoldenGateStyleHUD.isEmpty(sliderFraction: 0.5, mute: true))
        #expect(GoldenGateStyleHUD.isEmpty(sliderFraction: 0, mute: false))
        #expect(!GoldenGateStyleHUD.isEmpty(sliderFraction: 1.0 / 16, mute: false))
    }
}
