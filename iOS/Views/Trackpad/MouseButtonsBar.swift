import SwiftUI

struct MouseButtonsBar: View {
    @Bindable var viewModel: PocketPointerViewModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        HStack(spacing: horizontalSizeClass == .regular ? 12 : 10) {
            HoldableMouseButton(
                title: "Left Click",
                isHeld: viewModel.isLeftButtonHeld,
                isCompact: viewModel.settings.trackpadStyle == .compact,
                onDown: { viewModel.mouseButtonDown(.left) },
                onUp: { viewModel.mouseButtonUp(.left) }
            )

            if viewModel.settings.showMiddleClickButton {
                HoldableMouseButton(
                    title: "Mid",
                    isHeld: viewModel.isMiddleButtonHeld,
                    isCompact: viewModel.settings.trackpadStyle == .compact,
                    onDown: { viewModel.mouseButtonDown(.middle) },
                    onUp: { viewModel.mouseButtonUp(.middle) }
                )
                .frame(maxWidth: 74)
            }

            HoldableMouseButton(
                title: "Right Click",
                isHeld: viewModel.isRightButtonHeld,
                isCompact: viewModel.settings.trackpadStyle == .compact,
                onDown: { viewModel.mouseButtonDown(.right) },
                onUp: { viewModel.mouseButtonUp(.right) }
            )

            // Keyboard toggle button
            Button {
                viewModel.haptics.selectionTick(enabled: viewModel.settings.interfaceHapticsEnabled)
                withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                    viewModel.isKeyboardVisible.toggle()
                }
            } label: {
                Image(systemName: viewModel.isKeyboardVisible ? "keyboard.chevron.compact.down" : "keyboard")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(viewModel.isKeyboardVisible ? .white : .primary)
                    .frame(width: 56, height: buttonHeight)
                    .background(
                        viewModel.isKeyboardVisible
                        ? AnyShapeStyle(Color.accentColor)
                        : AnyShapeStyle(Color(.secondarySystemBackground)),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(viewModel.isKeyboardVisible ? "Hide Keyboard" : "Show Keyboard")
        }
        .frame(maxWidth: .infinity)
    }

    private var buttonHeight: CGFloat {
        if horizontalSizeClass == .regular {
            return viewModel.settings.trackpadStyle == .compact ? 50 : 58
        }
        return viewModel.settings.trackpadStyle == .compact ? 46 : 54
    }
}

/// Mouse button supporting both instant taps and sustained press-and-hold (for drag-and-drop).
private struct HoldableMouseButton: View {
    let title: String
    let isHeld: Bool
    let isCompact: Bool
    let onDown: () -> Void
    let onUp: () -> Void

    @State private var isPressed = false

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(isHeld ? .white : .primary)
            .frame(maxWidth: .infinity)
            .frame(height: isCompact ? 46 : 54)
            .background(
                isHeld ? Color.accentColor.opacity(0.88) : Color(.secondarySystemBackground),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isHeld ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: 1)
            )
            .scaleEffect(isHeld ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.08), value: isHeld)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !isPressed {
                            isPressed = true
                            onDown()
                        }
                    }
                    .onEnded { _ in
                        if isPressed {
                            isPressed = false
                            onUp()
                        }
                    }
            )
    }
}
