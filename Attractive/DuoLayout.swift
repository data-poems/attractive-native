import SwiftUI
import os

private let duoLog = Logger(subsystem: "com.lukesteuber.attractive", category: "duo")

// iPhone Duo support (iOS 27.1+).
//
// While the Duo's hinge is bent, the attractor and its controls sit in a
// system `ArrangementView` split that follows the fold: side by side when the
// phone is folded like a book, attractor on top and controls below when it
// stands like a laptop. Everywhere else ContentView keeps its original
// full-screen layout: the Duo open flat or closed, other iPhones, iPad, and
// iOS before 27.1. Flat, the inner display is one screen, so the attractor
// fills it.
//
// Layout decisions use the fold's reserved region, as Apple asks; the hinge
// angle drives only the optional "fold to turn" effect.

// MARK: - Fold detection

extension View {
    /// Reports whether an active fold runs across this view's display: a
    /// `.division` reserved region with `isActive`, which the Duo's inner
    /// display reports only while the hinge is bent (book or laptop pose).
    /// Open flat, the region is still listed but inactive, so this is `false`,
    /// as it is on the outer display, other iPhones and iPads. Before iOS 27.1
    /// this never fires and the binding keeps its initial `false`.
    @ViewBuilder
    func detectsActiveFold(_ foldActive: Binding<Bool>) -> some View {
        if #available(iOS 27.1, *) {
            onGeometryChange(for: Bool.self) { proxy in
                proxy.reservedRegions(kind: .division).contains { $0.isActive }
            } action: {
                duoLog.debug("fold active \($0, privacy: .public)")
                foldActive.wrappedValue = $0
            }
        } else {
            self
        }
    }
}

// MARK: - Split layout

/// The Duo layout while the hinge is bent: attractor in the primary pane,
/// Tune / Math and the control bar in the secondary pane.
///
/// The panes take no fold padding of their own: the arrangement keeps both off
/// the fold. Don't pad a pane from its reserved regions either. Mid-rotation
/// (laptop to book) the old arrangement straddles the new fold for a moment;
/// padding that changes the pane's size changes the region it measures, the
/// two never settled, and the app hung on the main thread (2026-11-29).
@available(iOS 27.1, *)
struct DuoSplitLayout<Stage: View>: View {
    @Bindable var settings: AttractiveSettings
    /// Cumulative extra yaw (radians) for the 3D view from the hinge.
    @Binding var hingeYaw: Double
    let present: (ContentView.ActiveSheet) -> Void
    @ViewBuilder let stage: () -> Stage

    /// Off by default: folding the phone shouldn't spin the view until the
    /// person asks for it. Per device, not synced.
    @AppStorage("duo.hingeTurnsView") private var hingeTurnsView = false
    /// Hinge angle (degrees) at the previous partially-open update; nil while
    /// the phone is closed or flat, so each fold starts from where the view is.
    @State private var lastHingeDegrees: Double?

    var body: some View {
        ArrangementView {
            stage()
        } secondary: {
            DuoControlPane(settings: settings,
                           hingeTurnsView: $hingeTurnsView,
                           present: present)
        }
        .arrangementViewStyle(.split)
        .onHingeChange(isEnabled: hingeTurnsView) { _, new in
            if let hinge = new.hinge {
                duoLog.debug("hinge \(Self.name(hinge.status), privacy: .public) \(hinge.angle.degrees, format: .fixed(precision: 1), privacy: .public)°")
            }
            guard let hinge = new.hinge, hinge.status == .partiallyOpen else {
                lastHingeDegrees = nil
                return
            }
            let degrees = hinge.angle.degrees
            if let last = lastHingeDegrees {
                // Two degrees of turn per degree of hinge: a comfortable fold
                // from about 70° to 140° turns the attractor most of the way round.
                hingeYaw += (degrees - last) * 2 * .pi / 180
            }
            lastHingeDegrees = degrees
        }
        .onChange(of: hingeTurnsView) { _, on in
            if !on { lastHingeDegrees = nil }
        }
    }

    private static func name(_ status: DeviceHinge.Status) -> String {
        switch status {
        case .closed: "closed"
        case .partiallyOpen: "partiallyOpen"
        case .fullyOpen: "fullyOpen"
        default: "unknown"
        }
    }
}

/// Secondary pane: the parameter sliders and the equations on a segmented
/// control (they were the Tune inspector and the Math sheet), the optional
/// hinge toggle, and the rest of the control bar.
@available(iOS 27.1, *)
private struct DuoControlPane: View {
    enum Panel: String, CaseIterable, Identifiable {
        case tune = "Tune", math = "Math"
        var id: Self { self }
    }

    @Bindable var settings: AttractiveSettings
    @Binding var hingeTurnsView: Bool
    let present: (ContentView.ActiveSheet) -> Void

    /// Remembered per device, so the pane reopens on the panel last used.
    @AppStorage("duo.panel") private var panel: Panel = .tune

    var body: some View {
        VStack(spacing: 0) {
            header

            Group {
                switch panel {
                case .tune: ParameterPanel(settings: settings, embedded: true)
                case .math: EquationView(settings: settings, embedded: true)
                }
            }
            .frame(maxHeight: .infinity)

            hingeRow
            bar
        }
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    /// A plain header rather than a NavigationStack bar: inside an
    /// arrangement pane on iOS 27.2 the nested stack's bar didn't draw.
    private var header: some View {
        HStack(spacing: 12) {
            Picker("Panel", selection: $panel) {
                ForEach(Panel.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 260)

            Spacer(minLength: 0)

            if panel == .tune {
                Button("Reset") { settings.resetParameters() }
                    .disabled(!settings.hasParameterOverrides)
                    .tint(settings.accentColor)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1)
        }
    }

    private var hingeRow: some View {
        Toggle(isOn: $hingeTurnsView) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Fold to turn")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                Text(settings.viewMode == .scene3D
                     ? "Open or close the hinge part way to turn the 3D view."
                     : "Turns the 3D view; switch to 3D to use it.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(settings.accentColor)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .overlay(alignment: .top) {
            Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1)
        }
    }

    private var bar: some View {
        HStack(spacing: 14) {
            ControlBarButton(system: "circle.grid.cross", label: settings.attractor.displayName) {
                present(.picker)
            }
            ControlBarButton(system: "graduationcap", label: "Learn") {
                present(.lessons)
            }
            ControlBarButton(system: settings.viewMode == .scene3D ? "cube" : "square.on.square",
                             label: settings.viewMode.displayName,
                             a11yLabel: settings.viewMode == .scene3D
                                 ? "Switch to 2D canvas" : "Switch to 3D phase space") {
                settings.viewMode = settings.viewMode == .scene3D ? .canvas2D : .scene3D
            }
            ControlBarButton(system: "paintbrush.pointed", label: "Style") {
                present(.settings)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) {
            Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1)
        }
    }
}
