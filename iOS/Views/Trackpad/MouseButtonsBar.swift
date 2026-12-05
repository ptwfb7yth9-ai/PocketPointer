import SwiftUI
import UIKit

struct MouseButtonsBar: View {
    @Bindable var viewModel: PocketPointerViewModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var isPadLayout: Bool {
        horizontalSizeClass == .regular && verticalSizeClass == .regular
    }

    private var isCompactLandscape: Bool {
        verticalSizeClass == .compact
    }

    var body: some View {
        HStack(spacing: isPadLayout ? 12 : (isCompactLandscape ? 8 : 10)) {
            HoldableMouseButton(
                title: "Left Click",
                isHeld: viewModel.isLeftButtonHeld,
                height: buttonHeight,
                onDown: { viewModel.mouseButtonDown(.left) },
                onUp: { viewModel.mouseButtonUp(.left) }
            )

            if viewModel.settings.showMiddleClickButton {
                HoldableMouseButton(
                    title: "Mid",
                    isHeld: viewModel.isMiddleButtonHeld,
                    height: buttonHeight,
                    onDown: { viewModel.mouseButtonDown(.middle) },
                    onUp: { viewModel.mouseButtonUp(.middle) }
                )
                .frame(maxWidth: isCompactLandscape ? 54 : 74)
            }

            HoldableMouseButton(
                title: "Right Click",
                isHeld: viewModel.isRightButtonHeld,
                height: buttonHeight,
                onDown: { viewModel.mouseButtonDown(.right) },
                onUp: { viewModel.mouseButtonUp(.right) }
            )

            // One-finger vertical scroll bar toggle (hidden in compact landscape when keyboard is open)
            if !isCompactLandscape || !viewModel.isKeyboardVisible {
                scrollBarToggleButton
            }

            // Keyboard toggle button
            Button {
                viewModel.haptics.selectionTick(enabled: viewModel.settings.interfaceHapticsEnabled)
                withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                    viewModel.isKeyboardVisible.toggle()
                }
            } label: {
                Image(systemName: viewModel.isKeyboardVisible ? "keyboard.chevron.compact.down" : "keyboard")
                    .font(.system(size: isCompactLandscape ? 17 : 19, weight: .semibold))
                    .foregroundStyle(viewModel.isKeyboardVisible ? .white : .primary)
                    .frame(width: isCompactLandscape ? 48 : 54, height: buttonHeight)
                    .background(
                        viewModel.isKeyboardVisible
                        ? AnyShapeStyle(Color.accentColor)
                        : AnyShapeStyle(Color(.secondarySystemBackground)),
                        in: RoundedRectangle(cornerRadius: isCompactLandscape ? 12 : 14, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: isCompactLandscape ? 12 : 14, style: .continuous)
                            .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(viewModel.isKeyboardVisible ? "Hide Keyboard" : "Show Keyboard")
        }
        .frame(maxWidth: .infinity)
    }

    private var scrollBarToggleButton: some View {
        let isEnabled = viewModel.settings.oneFingerScrollBarEnabled
        let isActivelyShown = isEnabled && !viewModel.isKeyboardVisible

        return Button {
            viewModel.haptics.selectionTick(enabled: viewModel.settings.interfaceHapticsEnabled)
            withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                if viewModel.isKeyboardVisible {
                    viewModel.isKeyboardVisible = false
                    viewModel.settings.oneFingerScrollBarEnabled = true
                } else {
                    viewModel.settings.oneFingerScrollBarEnabled.toggle()
                }
            }
        } label: {
            Image(systemName: "arrow.up.and.down")
                .font(.system(size: isCompactLandscape ? 16 : 18, weight: .semibold))
                .foregroundStyle(
                    isActivelyShown
                    ? Color.white
                    : (isEnabled ? Color.accentColor : Color.primary)
                )
                .frame(width: isCompactLandscape ? 48 : 50, height: buttonHeight)
                .background(
                    isActivelyShown
                    ? AnyShapeStyle(Color.accentColor)
                    : AnyShapeStyle(Color(.secondarySystemBackground)),
                    in: RoundedRectangle(cornerRadius: isCompactLandscape ? 12 : 14, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: isCompactLandscape ? 12 : 14, style: .continuous)
                        .stroke(
                            isEnabled && viewModel.isKeyboardVisible
                            ? Color.accentColor.opacity(0.5)
                            : Color.primary.opacity(0.08),
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isActivelyShown ? "Hide One-Finger Scroll Bar" : "Show One-Finger Scroll Bar")
    }

    private var buttonHeight: CGFloat {
        if isPadLayout {
            return viewModel.settings.trackpadStyle == .compact ? 50 : 58
        }
        if isCompactLandscape {
            return 42
        }
        return viewModel.settings.trackpadStyle == .compact ? 46 : 54
    }
}

/// Mouse button supporting both instant taps and sustained press-and-hold (for drag-and-drop).
/// Uses a native UIKit touch overlay with `isExclusiveTouch = false` so users can hold a mouse
/// button with one finger while simultaneously moving/dragging on the trackpad with another.
private struct HoldableMouseButton: View {
    let title: String
    let isHeld: Bool
    let height: CGFloat
    let onDown: () -> Void
    let onUp: () -> Void

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 6)
            .foregroundStyle(isHeld ? .white : .primary)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(
                isHeld ? Color.accentColor.opacity(0.88) : Color(.secondarySystemBackground),
                in: RoundedRectangle(cornerRadius: height <= 44 ? 12 : 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: height <= 44 ? 12 : 14, style: .continuous)
                    .stroke(isHeld ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: 1)
            )
            .overlay(
                HoldableButtonTouchOverlay(onDown: onDown, onUp: onUp)
                    .clipShape(RoundedRectangle(cornerRadius: height <= 44 ? 12 : 14, style: .continuous))
            )
            .scaleEffect(isHeld ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.08), value: isHeld)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(title)
    }
}

private struct HoldableButtonTouchOverlay: UIViewRepresentable {
    let onDown: () -> Void
    let onUp: () -> Void

    func makeUIView(context: Context) -> HoldableButtonUIView {
        let view = HoldableButtonUIView()
        view.onDown = onDown
        view.onUp = onUp
        return view
    }

    func updateUIView(_ uiView: HoldableButtonUIView, context: Context) {
        uiView.onDown = onDown
        uiView.onUp = onUp
    }

    static func dismantleUIView(_ uiView: HoldableButtonUIView, coordinator: ()) {
        uiView.releaseIfPressed()
    }
}

final class HoldableButtonUIView: UIView {
    var onDown: (() -> Void)?
    var onUp: (() -> Void)?

    private var activeTouch: UITouch?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = false
        isExclusiveTouch = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func releaseIfPressed() {
        guard activeTouch != nil else { return }
        activeTouch = nil
        onUp?()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil, let touch = touches.first else { return }
        activeTouch = touch
        onDown?()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let tracked = activeTouch, touches.contains(tracked) else { return }
        activeTouch = nil
        onUp?()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let tracked = activeTouch, touches.contains(tracked) else { return }
        activeTouch = nil
        onUp?()
    }
}
