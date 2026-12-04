import SwiftUI

struct VirtualKeyboardView: View {
    @Bindable var viewModel: PocketPointerViewModel
    @Bindable var keyboard: KeyboardController
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var textBuffer: String = ""
    @State private var sendReturnWithText: Bool = false
    @FocusState private var isTextFieldFocused: Bool

    private var isPadLayout: Bool {
        horizontalSizeClass == .regular
    }

    private var numberKeyHeight: CGFloat { isPadLayout ? 54 : 36 }
    private var mainKeyHeight: CGFloat { isPadLayout ? 64 : 40 }
    private var actionKeyHeight: CGFloat { isPadLayout ? 58 : 40 }
    private var arrowKeyHeight: CGFloat { isPadLayout ? 48 : 34 }
    private var keySpacing: CGFloat { isPadLayout ? 8 : 4 }
    private var keyFontSize: CGFloat { isPadLayout ? 22 : 16 }
    private var modifierFontSize: CGFloat { isPadLayout ? 20 : 16 }

    private var isShiftActive: Bool {
        keyboard.state(for: .shift) != .inactive
    }

    var body: some View {
        VStack(spacing: 7) {
            modeHeaderBar

            if keyboard.inputMode == .keyEvents {
                utilityStripBar
                keyRowsSection
                bottomActionRow
            } else {
                textEntryModePanel
            }
        }
        .padding(.horizontal, isPadLayout ? 14 : 8)
        .padding(.vertical, isPadLayout ? 14 : 10)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemBackground).opacity(0.95), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .onChange(of: keyboard.inputMode) { _, newMode in
            if newMode == .textEntry {
                keyboard.releaseAllModifiers()
                isTextFieldFocused = true
            } else {
                isTextFieldFocused = false
            }
        }
    }

    // MARK: - Mode Switcher & Modifier Status

    private var modeHeaderBar: some View {
        HStack(spacing: 8) {
            Picker("Input Mode", selection: $keyboard.inputMode) {
                ForEach(KeyboardInputMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 210)

            Spacer()

            if keyboard.inputMode == .keyEvents {
                if !keyboard.activeModifierFlags.isEmpty {
                    Button {
                        keyboard.releaseAllModifiers()
                        viewModel.haptics.selectionTick(enabled: viewModel.settings.keyboardHapticsEnabled)
                    } label: {
                        HStack(spacing: 4) {
                            Text(keyboard.activeModifierFlags.symbolsDescription)
                                .font(.caption.weight(.bold))
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption2)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.accentColor, in: Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Menu {
                        ForEach(KeyboardUtilityStrip.allCases) { strip in
                            Button {
                                keyboard.utilityStrip = strip
                            } label: {
                                Label(
                                    strip.title,
                                    systemImage: keyboard.utilityStrip == strip ? "checkmark" : ""
                                )
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(keyboard.utilityStrip.title)
                                .font(.caption.weight(.medium))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                    }
                }
            }

            Button {
                keyboard.releaseAllModifiers()
                isTextFieldFocused = false
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    viewModel.isKeyboardVisible = false
                }
            } label: {
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .background(Color(.tertiarySystemFill), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss Keyboard")
        }
    }

    // MARK: - Utility Bar (Shortcuts / F1–F12 / Navigation)

    private var utilityStripBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                switch keyboard.utilityStrip {
                case .shortcuts:
                    ForEach(KeyboardLayoutCatalog.quickShortcuts) { shortcut in
                        Button {
                            viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                            if shortcut.modifiers.isEmpty {
                                keyboard.tapKey(shortcut.keyCode)
                            } else {
                                keyboard.sendShortcut(key: shortcut.keyCode, modifiers: shortcut.modifiers)
                            }
                        } label: {
                            Text(shortcut.label)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                case .functionKeys:
                    ForEach(KeyboardLayoutCatalog.functionKeys) { spec in
                        Button {
                            viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                            keyboard.tapKey(spec.keyCode)
                        } label: {
                            Text(spec.label)
                                .font(.caption.monospaced().weight(.semibold))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                case .navigation:
                    ForEach(KeyboardLayoutCatalog.navigationKeys) { spec in
                        Button {
                            viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                            keyboard.tapKey(spec.keyCode)
                        } label: {
                            Text(spec.label)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    // MARK: - Main Key Grid (Numbers + Letters or Symbols)

    private var keyRowsSection: some View {
        VStack(spacing: isPadLayout ? 8 : 6) {
            // Number row always accessible for Mac shortcuts and numeric entry
            HStack(spacing: keySpacing) {
                ForEach(KeyboardLayoutCatalog.numberRow(for: viewModel.settings.keyboardLayout)) { spec in
                    keyButton(for: spec, height: numberKeyHeight)
                }
            }

            if keyboard.isSymbolsLayerActive {
                ForEach(Array(KeyboardLayoutCatalog.symbolRows(for: viewModel.settings.keyboardLayout).enumerated()), id: \.offset) { _, row in
                    HStack(spacing: keySpacing) {
                        ForEach(row) { spec in
                            keyButton(for: spec, height: mainKeyHeight)
                        }
                    }
                }
            } else {
                let rows = KeyboardLayoutCatalog.letterRows(for: viewModel.settings.keyboardLayout)
                // Row 1 (QWERTYUIOP)
                HStack(spacing: keySpacing) {
                    ForEach(rows[0]) { spec in
                        keyButton(for: spec, height: mainKeyHeight)
                    }
                }

                // Row 2 (ASDFGHJKL)
                HStack(spacing: keySpacing) {
                    ForEach(rows[1]) { spec in
                        keyButton(for: spec, height: mainKeyHeight)
                    }
                }
                .padding(.horizontal, rows[1].count < 10 ? (isPadLayout ? 26 : 14) : 0)

                // Row 3 (Shift + ZXCVBNM + Delete)
                HStack(spacing: keySpacing) {
                    ModifierKeyButton(
                        symbol: "⇧",
                        label: nil,
                        state: keyboard.state(for: .shift),
                        width: isPadLayout ? 96 : 44,
                        height: mainKeyHeight,
                        fontSize: modifierFontSize,
                        onTap: {
                            let newState = keyboard.tapModifier(.shift)
                            if newState == .locked {
                                viewModel.haptics.modifierLock(enabled: viewModel.settings.keyboardHapticsEnabled)
                            } else {
                                viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                            }
                        },
                        onLongPress: {
                            keyboard.toggleLockModifier(.shift)
                            viewModel.haptics.modifierLock(enabled: viewModel.settings.keyboardHapticsEnabled)
                        }
                    )

                    ForEach(rows[2]) { spec in
                        keyButton(for: spec, height: mainKeyHeight)
                    }

                    RepeatableKeyButton(
                        systemImage: "delete.left",
                        width: isPadLayout ? 96 : 44,
                        height: mainKeyHeight,
                        iconSize: isPadLayout ? 20 : 15,
                        repeatEnabled: viewModel.settings.keyRepeatEnabled,
                        onTrigger: {
                            viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                            keyboard.tapKey(.delete)
                        }
                    )
                }
            }
        }
    }

    // MARK: - Bottom Modifier, Space, Return & Arrow Cluster

    private var bottomActionRow: some View {
        VStack(spacing: isPadLayout ? 8 : 6) {
            HStack(spacing: isPadLayout ? 7 : 5) {
                // Symbols / ABC layer toggle
                Button {
                    viewModel.haptics.selectionTick(enabled: viewModel.settings.keyboardHapticsEnabled)
                    keyboard.isSymbolsLayerActive.toggle()
                } label: {
                    Text(keyboard.isSymbolsLayerActive ? "ABC" : "#+=")
                        .font(.system(size: isPadLayout ? 16 : 12, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: isPadLayout ? 86 : 42, height: actionKeyHeight)
                        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                modifierButton(symbol: "⌃", modifier: .control, width: isPadLayout ? 76 : 38)
                modifierButton(symbol: "⌥", modifier: .option, width: isPadLayout ? 76 : 38)
                modifierButton(symbol: "⌘", modifier: .command, width: isPadLayout ? 86 : 42)

                // Space bar
                Button {
                    viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                    keyboard.tapKey(.space)
                } label: {
                    Text("space")
                        .font(.system(size: isPadLayout ? 18 : 15, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity)
                        .frame(height: actionKeyHeight)
                        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                // Return key
                Button {
                    viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                    keyboard.tapKey(.returnKey)
                } label: {
                    Image(systemName: "return")
                        .font(.system(size: isPadLayout ? 20 : 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: isPadLayout ? 118 : 56, height: actionKeyHeight)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            // Compact Arrow Keys + Tab/Delete row
            HStack(spacing: 6) {
                Button {
                    viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                    keyboard.tapKey(.tab)
                } label: {
                    Label("Tab", systemImage: "arrow.right.to.line")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, isPadLayout ? 14 : 10)
                        .frame(height: arrowKeyHeight)
                        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)

                if keyboard.isSymbolsLayerActive {
                    RepeatableKeyButton(
                        systemImage: "delete.left",
                        width: isPadLayout ? 58 : 44,
                        height: arrowKeyHeight,
                        repeatEnabled: viewModel.settings.keyRepeatEnabled,
                        onTrigger: {
                            viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                            keyboard.tapKey(.delete)
                        }
                    )
                }

                Spacer()

                HStack(spacing: isPadLayout ? 6 : 5) {
                    RepeatableKeyButton(
                        systemImage: "chevron.left",
                        width: isPadLayout ? 54 : 42,
                        height: arrowKeyHeight,
                        repeatEnabled: viewModel.settings.keyRepeatEnabled,
                        onTrigger: {
                            viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                            keyboard.tapKey(.leftArrow)
                        }
                    )
                    RepeatableKeyButton(
                        systemImage: "chevron.up",
                        width: isPadLayout ? 54 : 42,
                        height: arrowKeyHeight,
                        repeatEnabled: viewModel.settings.keyRepeatEnabled,
                        onTrigger: {
                            viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                            keyboard.tapKey(.upArrow)
                        }
                    )
                    RepeatableKeyButton(
                        systemImage: "chevron.down",
                        width: isPadLayout ? 54 : 42,
                        height: arrowKeyHeight,
                        repeatEnabled: viewModel.settings.keyRepeatEnabled,
                        onTrigger: {
                            viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                            keyboard.tapKey(.downArrow)
                        }
                    )
                    RepeatableKeyButton(
                        systemImage: "chevron.right",
                        width: isPadLayout ? 54 : 42,
                        height: arrowKeyHeight,
                        repeatEnabled: viewModel.settings.keyRepeatEnabled,
                        onTrigger: {
                            viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                            keyboard.tapKey(.rightArrow)
                        }
                    )
                }
            }
        }
    }

    // MARK: - Text Entry Mode (Committed Unicode Text)

    private var textEntryModePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "text.cursor")
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
                Text("Text Entry Mode sends committed text directly to your Mac and clears immediately.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                TextField("Type or dictate text for Mac…", text: $textBuffer, axis: .vertical)
                    .lineLimit(1...3)
                    .textFieldStyle(.plain)
                    .focused($isTextFieldFocused)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .submitLabel(.send)
                    .onSubmit {
                        commitTextBuffer()
                    }

                Button {
                    commitTextBuffer()
                } label: {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(
                            textBuffer.isEmpty ? Color.secondary.opacity(0.35) : Color.accentColor,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
                .disabled(textBuffer.isEmpty)
            }

            HStack {
                Toggle("Press Return after sending", isOn: $sendReturnWithText)
                    .font(.caption)
                    .tint(Color.accentColor)

                Spacer()

                if !textBuffer.isEmpty {
                    Button("Clear") {
                        textBuffer = ""
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func commitTextBuffer() {
        let toSend = textBuffer
        guard !toSend.isEmpty else { return }
        keyboard.sendCommittedText(toSend)
        if sendReturnWithText {
            keyboard.tapKey(.returnKey)
        }
        textBuffer = ""
        viewModel.haptics.notifySuccess(enabled: viewModel.settings.keyboardHapticsEnabled)
    }

    // MARK: - Key Builders

    private func keyButton(for spec: VirtualKeySpec, height: CGFloat) -> some View {
        let displayText = (isShiftActive ? spec.shiftedLabel : nil) ?? spec.label
        return Button {
            viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
            keyboard.tapKey(spec.keyCode, extraModifiers: spec.extraModifiers)
        } label: {
            Text(displayText)
                .font(.system(size: keyFontSize, weight: .medium))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: isPadLayout ? 10 : 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: isPadLayout ? 10 : 8, style: .continuous)
                        .stroke(Color.primary.opacity(0.06), lineWidth: 0.75)
                )
        }
        .buttonStyle(KeyCapPressStyle())
    }

    private func modifierButton(symbol: String, modifier: ModifierFlags, width: CGFloat) -> some View {
        ModifierKeyButton(
            symbol: symbol,
            label: nil,
            state: keyboard.state(for: modifier),
            width: width,
            height: actionKeyHeight,
            fontSize: modifierFontSize,
            onTap: {
                let newState = keyboard.tapModifier(modifier)
                if newState == .locked {
                    viewModel.haptics.modifierLock(enabled: viewModel.settings.keyboardHapticsEnabled)
                } else {
                    viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                }
            },
            onLongPress: {
                keyboard.toggleLockModifier(modifier)
                viewModel.haptics.modifierLock(enabled: viewModel.settings.keyboardHapticsEnabled)
            }
        )
    }
}

private struct ModifierKeyButton: View {
    let symbol: String
    let label: String?
    let state: ModifierActivationState
    let width: CGFloat
    let height: CGFloat
    var fontSize: CGFloat = 16
    let onTap: () -> Void
    let onLongPress: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Text(symbol)
                .font(.system(size: fontSize, weight: .semibold))
                .foregroundStyle(foregroundColor)
                .frame(width: width, height: height)
                .background(backgroundColor, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(borderColor, lineWidth: state == .momentary ? 1.5 : 1)
                )

            if state == .locked {
                Circle()
                    .fill(Color.white)
                    .frame(width: 5, height: 5)
                    .padding(4)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .onLongPressGesture(minimumDuration: 0.35, perform: onLongPress)
        .accessibilityLabel("Modifier \(symbol), \(state == .locked ? "locked" : state == .momentary ? "active" : "inactive")")
    }

    private var foregroundColor: Color {
        switch state {
        case .inactive: return .primary
        case .momentary: return Color.accentColor
        case .locked: return .white
        }
    }

    private var backgroundColor: Color {
        switch state {
        case .inactive: return Color(.tertiarySystemBackground)
        case .momentary: return Color.accentColor.opacity(0.18)
        case .locked: return Color.accentColor
        }
    }

    private var borderColor: Color {
        switch state {
        case .inactive: return Color.primary.opacity(0.06)
        case .momentary: return Color.accentColor
        case .locked: return Color.accentColor
        }
    }
}

private struct RepeatableKeyButton: View {
    let systemImage: String
    let width: CGFloat
    let height: CGFloat
    var iconSize: CGFloat = 15
    let repeatEnabled: Bool
    let onTrigger: () -> Void

    @State private var isPressed = false
    @State private var repeatTask: Task<Void, Never>?

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: iconSize, weight: .semibold))
            .foregroundStyle(isPressed ? .white : .primary)
            .frame(width: width, height: height)
            .background(
                isPressed ? Color.accentColor : Color(.tertiarySystemBackground),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !isPressed else { return }
                        isPressed = true
                        onTrigger()
                        if repeatEnabled {
                            repeatTask?.cancel()
                            repeatTask = Task {
                                try? await Task.sleep(for: .milliseconds(360))
                                while !Task.isCancelled {
                                    await MainActor.run { onTrigger() }
                                    try? await Task.sleep(for: .milliseconds(75))
                                }
                            }
                        }
                    }
                    .onEnded { _ in
                        isPressed = false
                        repeatTask?.cancel()
                        repeatTask = nil
                    }
            )
            .onDisappear {
                repeatTask?.cancel()
                repeatTask = nil
            }
    }
}

private struct KeyCapPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .brightness(configuration.isPressed ? 0.08 : 0)
            .animation(.easeOut(duration: 0.06), value: configuration.isPressed)
    }
}
