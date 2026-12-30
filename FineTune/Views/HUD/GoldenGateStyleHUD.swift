// FineTune/Views/HUD/GoldenGateStyleHUD.swift
import SwiftUI

/// Live values behind `GoldenGateStyleHUD`. The controller mutates these inside
/// `withAnimation`, so the bar glides between steps while the panel stays up.
@Observable
@MainActor
final class GoldenGateHUDModel {
    var sliderFraction: Double = 0
    var mute = false
    var barStyle: GoldenGateBarStyle = .segmented
    var isPointerInside = false
    /// Drives the appear/disappear transition; the panel is ordered out once it settles at `false`.
    var isPresented = false
    /// Replaces scaling, growing refraction and gliding with a plain fade.
    var reduceMotion = false
}

/// Glass volume pill modelled on the keyboard volume HUD in macOS 27.2 and later: speaker on the
/// left, segmented bar on the right, no device name or percentage. Under the pointer the bar turns
/// smooth and gains a knob.
///
/// Dimensions and colors were measured from macOS 27.3.
struct GoldenGateStyleHUD: View {
    let model: GoldenGateHUDModel
    var onSliderChange: ((Double) -> Void)? = nil
    var onHoverChange: ((Bool) -> Void)? = nil

    // MARK: - Metrics

    static let pillSize = CGSize(width: 307, height: 66)
    /// Clear space around the pill so the glass edge and shadow are not cut off by the panel.
    static let panelInset: CGFloat = 16
    static let panelSize = CGSize(
        width: pillSize.width + panelInset * 2,
        height: pillSize.height + panelInset * 2
    )

    static let barSize = CGSize(width: 214, height: 4)
    private static let barLeading: CGFloat = 62
    private static let segmentCount = 16
    private static let segmentGap: CGFloat = 1
    static let knobSize = CGSize(width: 18, height: 14)
    private static let iconLeading: CGFloat = 16
    private static let iconPointSize: CGFloat = 26
    /// Scale the pill grows from and shrinks to, pinned at its top edge.
    private static let hiddenScale: CGFloat = 0.88

    /// Clear glass alone would hide white controls over a white page, and black ones over a dark
    /// page. The dark tint is matched to macOS 27.3 over a dark background; over white it comes
    /// out slightly lighter than macOS.
    static let darkDimming = 0.22
    static let lightDimming = 0.25
    /// macOS deepens the colors behind its HUD.
    static let glassSaturation = 1.5

    // MARK: - Animation

    // Springs, so a key press part-way through carries on from the current speed and position.
    static let appear: Animation = .smooth(duration: 0.35)
    static let disappear: Animation = .smooth(duration: 0.65)
    /// The glass outlasts the controls on the way out, as in macOS.
    static let glassDisappear: Animation = .smooth(duration: 0.9)
    static let levelChange: Animation = .smooth(duration: 0.25)
    static let muteChange: Animation = .spring(duration: 0.3, bounce: 0.3)
    static let reducedMotionFade: Animation = .easeOut(duration: 0.15)
    /// Lets the pill arrive at the old level before the bar moves, as macOS does.
    static let levelDelayOnAppear: TimeInterval = 0.12
    /// A larger change since the HUD was last up did not come from this key press, so it is not animated.
    static let maxGlideOnAppear = 2.5 / 16

    static func glidesOnAppear(from old: Double, to new: Double) -> Bool {
        abs(new - old) <= maxGlideOnAppear
    }

    @Environment(\.colorScheme) private var colorScheme
    /// Keeps the knob under the pointer when it is dragged to zero.
    @GestureState private var isDragging = false

    // MARK: - Derived state

    static func symbolName(sliderFraction: Double, mute: Bool) -> String {
        guard !mute else { return "speaker.slash.fill" }
        switch Int((sliderFraction * 100).rounded()) {
        case ...0:     return "speaker.slash.fill"
        case 1...33:   return "speaker.wave.1.fill"
        case 34...66:  return "speaker.wave.2.fill"
        default:       return "speaker.wave.3.fill"
        }
    }

    /// The bar empties, and the knob goes, while muted.
    static func isEmpty(sliderFraction: Double, mute: Bool) -> Bool {
        mute || sliderFraction <= 0.001
    }

    /// End of the filled part. With a knob this is the knob's middle, which like a system
    /// slider's stops short of the bar's ends so that the knob lines up with them.
    static func fillEnd(sliderFraction: Double, hasKnob: Bool) -> CGFloat {
        let inset = hasKnob ? knobSize.width / 2 : 0
        return inset + (barSize.width - inset * 2) * max(0, min(1, sliderFraction))
    }

    /// Dragging always shows the knob, so a drag maps to the knob's middle.
    static func fraction(atBarX x: CGFloat) -> Double {
        max(0, min(1, (x - knobSize.width / 2) / (barSize.width - knobSize.width)))
    }

    private var isSmooth: Bool {
        model.barStyle == .smooth || model.isPointerInside || isDragging
    }

    /// A concrete color: `.primary` turns vibrant on glass and tints the bar with whatever is behind it.
    private var ink: Color {
        colorScheme == .dark ? .white : .black
    }

    /// Applied to the controls as one layer, so the bar does not show through the knob.
    private var inkOpacity: Double {
        colorScheme == .dark ? 1 : 0.85
    }

    private var accessibilityDescription: String {
        model.mute ? "Muted" : "Volume \(Int((model.sliderFraction * 100).rounded())) percent"
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            HUDGlass(isPresented: model.isPresented, reduceMotion: model.reduceMotion)
                .transaction(value: model.isPresented) { transaction in
                    if !model.isPresented, !model.reduceMotion, transaction.animation != nil {
                        transaction.animation = Self.glassDisappear
                    }
                }
            // Beside the glass, not inside it: the glass blurs its own content as it forms.
            controls
                .compositingGroup()
                .opacity(model.isPresented ? inkOpacity : 0)
        }
        .frame(width: Self.pillSize.width, height: Self.pillSize.height)
        .contentShape(Capsule())
        // `.onHover` is not reliable in a panel that never has keyboard focus.
        .whenHovered { isInside in
            model.isPointerInside = isInside
            onHoverChange?(isInside)
        }
        .allowsHitTesting(model.isPresented)
        .scaleEffect(model.isPresented || model.reduceMotion ? 1 : Self.hiddenScale, anchor: .top)
        .padding(Self.panelInset)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityDescription)
    }

    private var controls: some View {
        ZStack(alignment: .leading) {
            icon
                .padding(.leading, Self.iconLeading)
            bar
                .padding(.leading, Self.barLeading)
        }
        .foregroundStyle(ink)
        .frame(width: Self.pillSize.width, height: Self.pillSize.height, alignment: .leading)
    }

    private var icon: some View {
        let name = Self.symbolName(sliderFraction: model.sliderFraction, mute: model.mute)
        let isSlashed = name.hasPrefix("speaker.slash")
        return Image(systemName: name)
            .font(.system(size: Self.iconPointSize, weight: .regular))
            .contentTransition(model.reduceMotion ? .identity : .opacity)
            // Only muting swaps the whole icon; the waves change in place.
            .id(isSlashed)
            .transition(model.reduceMotion ? .opacity : .scale(scale: 0.8).combined(with: .opacity))
            .animation(model.reduceMotion ? nil : Self.muteChange, value: isSlashed)
    }

    private var bar: some View {
        let isSmooth = isSmooth
        let isEmpty = Self.isEmpty(sliderFraction: model.sliderFraction, mute: model.mute)
        let fillEnd = Self.fillEnd(sliderFraction: isEmpty ? 0 : model.sliderFraction, hasKnob: isSmooth)
        return ZStack(alignment: .leading) {
            ZStack(alignment: .leading) {
                Rectangle().fill(ink.opacity(isSmooth ? 0.25 : 0.22))
                Rectangle().fill(ink).frame(width: isEmpty ? 0 : fillEnd)
            }
            .frame(width: Self.barSize.width, height: Self.barSize.height)
            .mask { barShape(isSmooth: isSmooth) }
            knob
                .opacity(isSmooth && (!isEmpty || isDragging) ? 1 : 0)
                .offset(x: fillEnd - Self.knobSize.width / 2)
        }
        .frame(width: Self.barSize.width, height: Self.barSize.height)
        .animation(model.reduceMotion ? nil : Self.levelChange, value: isSmooth)
        // Taller than the visible bar so it can be grabbed.
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($isDragging) { _, isDragging, _ in isDragging = true }
                .onChanged { drag in
                    let fraction = Self.fraction(atBarX: drag.location.x)
                    model.sliderFraction = fraction
                    model.mute = fraction <= 0.001
                    onSliderChange?(fraction)
                }
        )
    }

    /// Segments are openings over one continuous fill, so a level part-way through a segment
    /// fills it part-way.
    @ViewBuilder
    private func barShape(isSmooth: Bool) -> some View {
        if isSmooth {
            Capsule()
        } else {
            HStack(spacing: Self.segmentGap) {
                ForEach(0..<Self.segmentCount, id: \.self) { _ in Rectangle() }
            }
            .clipShape(Capsule())
        }
    }

    private var knob: some View {
        Capsule()
            .fill(ink)
            .frame(width: Self.knobSize.width, height: Self.knobSize.height)
            .shadow(color: .black.opacity(0.12), radius: 2.5, y: 1)
    }
}

/// System Liquid Glass, which follows the user's own glass, transparency and contrast settings.
/// Its rim and refraction need `HUDPanel.drawsActiveGlass`, which relies on the undocumented
/// `_hasActiveAppearance`; without that the glass is flat. Falls back to a material before macOS 26.
private struct HUDGlass: View {
    let isPresented: Bool
    let reduceMotion: Bool

    @Environment(\.colorScheme) private var colorScheme

    /// Clear glass alone leaves white controls invisible over a white page (and black ones over a
    /// dark page), so it is dimmed just enough to read them.
    private var dimming: Color {
        colorScheme == .dark ? .black.opacity(GoldenGateStyleHUD.darkDimming) : .white.opacity(GoldenGateStyleHUD.lightDimming)
    }

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer {
                ZStack {
                    // `.identity` cuts, so under Reduce Motion the glass stays put and fades instead.
                    if isPresented || reduceMotion {
                        Color.clear
                            .glassEffect(.clear.tint(dimming), in: .capsule)
                            // Grows the refraction in and out instead of cross-fading a picture of it.
                            .glassEffectTransition(reduceMotion ? .identity : .materialize)
                            .transition(.opacity)
                    }
                }
                .frame(width: GoldenGateStyleHUD.pillSize.width, height: GoldenGateStyleHUD.pillSize.height)
            }
            .saturation(GoldenGateStyleHUD.glassSaturation)
            .opacity(isPresented || !reduceMotion ? 1 : 0)
        } else {
            Capsule().fill(.regularMaterial).opacity(isPresented ? 1 : 0)
        }
    }
}

#Preview("Golden Gate — mid volume") {
    let model = GoldenGateHUDModel()
    model.sliderFraction = 0.5
    model.isPresented = true
    return GoldenGateStyleHUD(model: model).background(Color.orange)
}
