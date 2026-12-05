import SwiftUI
import UIKit

/// Tactile vertical edge strip allowing smooth one-finger scrolling on iPhone and iPad.
/// Tracks finger velocity 1:1 (not automatic/joystick scrolling), respects Natural Scrolling,
/// and uses its own independent sensitivity setting.
struct VerticalScrollStripView: View {
    @Bindable var viewModel: PocketPointerViewModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var isTouching: Bool = false
    @State private var normalizedFingerY: CGFloat = 0.5
    @State private var scrollDirection: Int = 0 // -1 = up, 0 = idle, 1 = down

    private var isPadLayout: Bool {
        horizontalSizeClass == .regular && verticalSizeClass == .regular
    }

    private var stripWidth: CGFloat {
        isPadLayout ? 54 : 46
    }

    private var isConnected: Bool {
        viewModel.client.connectionState.isConnected
    }

    var body: some View {
        GeometryReader { geometry in
            let height = max(geometry.size.height, 80)
            let indicatorHeight: CGFloat = isTouching ? 54 : 38
            let topInset: CGFloat = 28
            let bottomInset: CGFloat = 28
            let travelSpan = max(1, height - topInset - bottomInset - indicatorHeight)
            let indicatorY = topInset + normalizedFingerY * travelSpan

            ZStack {
                // Card container matching trackpadContainer aesthetic
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        isTouching
                        ? Color.accentColor.opacity(0.10)
                        : Color(.secondarySystemBackground).opacity(0.76)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(
                                isTouching
                                ? Color.accentColor.opacity(0.55)
                                : Color.primary.opacity(0.08),
                                lineWidth: isTouching ? 1.5 : 1
                            )
                    )

                // Subtle precision scroll-wheel ticks along center axis
                VStack(spacing: 10) {
                    ForEach(0..<tickCount(for: height), id: \.self) { _ in
                        Capsule()
                            .fill(Color.primary.opacity(isTouching ? 0.14 : 0.08))
                            .frame(width: 14, height: 1.5)
                    }
                }
                .padding(.vertical, 34)
                .allowsHitTesting(false)

                // Top & bottom directional chevrons
                VStack {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(scrollDirection < 0 ? Color.accentColor : Color.secondary.opacity(0.45))
                        .padding(.top, 10)

                    Spacer()

                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(scrollDirection > 0 ? Color.accentColor : Color.secondary.opacity(0.45))
                        .padding(.bottom, 10)
                }
                .allowsHitTesting(false)

                // Tactile thumb pill that tracks finger position while dragging and gently centers on release
                Capsule()
                    .fill(isTouching ? Color.accentColor : Color.primary.opacity(0.22))
                    .frame(width: isTouching ? 6 : 4, height: indicatorHeight)
                    .position(x: geometry.size.width / 2, y: indicatorY + indicatorHeight / 2)
                    .animation(
                        isTouching
                        ? .interactiveSpring(response: 0.12, dampingFraction: 0.9)
                        : .spring(response: 0.32, dampingFraction: 0.8),
                        value: normalizedFingerY
                    )
                    .animation(.easeOut(duration: 0.14), value: isTouching)
                    .allowsHitTesting(false)

                // Native UIKit 120Hz touch capture surface
                EdgeScrollTouchSurface(
                    sensitivity: viewModel.settings.oneFingerScrollSensitivity,
                    naturalScrolling: viewModel.settings.naturalScrolling,
                    isEnabled: isConnected,
                    onTouchStateChanged: { touching, normY, direction in
                        if touching && !isTouching {
                            viewModel.haptics.selectionTick(enabled: viewModel.settings.trackpadHapticsEnabled)
                        }
                        isTouching = touching
                        normalizedFingerY = touching ? normY : 0.5
                        scrollDirection = touching ? direction : 0
                    },
                    onCommands: { commands in
                        viewModel.handleTrackpadCommands(commands)
                    }
                )
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        }
        .frame(width: stripWidth)
        .frame(maxHeight: .infinity)
        .opacity(isConnected ? 1.0 : 0.45)
        .animation(.easeOut(duration: 0.14), value: isTouching)
        .accessibilityLabel("One-Finger Scroll Bar")
    }

    private func tickCount(for height: CGFloat) -> Int {
        let available = max(0, height - 88)
        return max(3, min(22, Int(available / 12)))
    }
}

/// Low-latency UIKit single-finger vertical scroll capture view.
private struct EdgeScrollTouchSurface: UIViewRepresentable {
    var sensitivity: Double
    var naturalScrolling: Bool
    var isEnabled: Bool
    var onTouchStateChanged: (_ isTouching: Bool, _ normalizedY: CGFloat, _ direction: Int) -> Void
    var onCommands: ([TrackpadCommand]) -> Void

    func makeUIView(context: Context) -> EdgeScrollUIView {
        let view = EdgeScrollUIView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = false
        view.isExclusiveTouch = false
        view.update(
            sensitivity: sensitivity,
            naturalScrolling: naturalScrolling,
            isEnabled: isEnabled,
            onTouchStateChanged: onTouchStateChanged,
            onCommands: onCommands
        )
        return view
    }

    func updateUIView(_ uiView: EdgeScrollUIView, context: Context) {
        uiView.update(
            sensitivity: sensitivity,
            naturalScrolling: naturalScrolling,
            isEnabled: isEnabled,
            onTouchStateChanged: onTouchStateChanged,
            onCommands: onCommands
        )
    }

    static func dismantleUIView(_ uiView: EdgeScrollUIView, coordinator: ()) {
        uiView.cancelActiveScroll()
    }
}

final class EdgeScrollUIView: UIView {
    private let engine = EdgeScrollEngine()
    private var isEnabledForScroll: Bool = false
    private var activeTouch: UITouch?
    private var lastTouchY: CGFloat = 0
    private var onTouchStateChanged: ((Bool, CGFloat, Int) -> Void)?
    private var onCommands: (([TrackpadCommand]) -> Void)?

    func update(
        sensitivity: Double,
        naturalScrolling: Bool,
        isEnabled: Bool,
        onTouchStateChanged: @escaping (Bool, CGFloat, Int) -> Void,
        onCommands: @escaping ([TrackpadCommand]) -> Void
    ) {
        engine.sensitivity = sensitivity
        engine.naturalScrolling = naturalScrolling
        if isEnabledForScroll && !isEnabled {
            cancelActiveScroll()
        }
        isEnabledForScroll = isEnabled
        self.onTouchStateChanged = onTouchStateChanged
        self.onCommands = onCommands
    }

    func cancelActiveScroll() {
        guard activeTouch != nil else { return }
        activeTouch = nil
        let commands = engine.cancel()
        if !commands.isEmpty {
            onCommands?(commands)
        }
        onTouchStateChanged?(false, 0.5, 0)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isEnabledForScroll, activeTouch == nil, let touch = touches.first else { return }
        activeTouch = touch
        let loc = touch.location(in: self)
        lastTouchY = loc.y
        engine.begin(y: Double(loc.y))
        onTouchStateChanged?(true, normalizedY(for: loc.y), 0)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isEnabledForScroll, let tracked = activeTouch, touches.contains(tracked) else { return }
        let loc = tracked.location(in: self)
        let dy = loc.y - lastTouchY
        lastTouchY = loc.y

        let commands = engine.move(y: Double(loc.y))
        if !commands.isEmpty {
            onCommands?(commands)
        }
        let direction: Int = dy < -0.5 ? -1 : (dy > 0.5 ? 1 : 0)
        onTouchStateChanged?(true, normalizedY(for: loc.y), direction)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let tracked = activeTouch, touches.contains(tracked) else { return }
        activeTouch = nil
        let commands = engine.end()
        if !commands.isEmpty {
            onCommands?(commands)
        }
        onTouchStateChanged?(false, 0.5, 0)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let tracked = activeTouch, touches.contains(tracked) else { return }
        cancelActiveScroll()
    }

    private func normalizedY(for y: CGFloat) -> CGFloat {
        guard bounds.height > 1 else { return 0.5 }
        return min(1, max(0, y / bounds.height))
    }
}
