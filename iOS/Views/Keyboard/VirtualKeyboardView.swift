import SwiftUI

struct VirtualKeyboardView: View {
    @Bindable var viewModel: PocketPointerViewModel
    @Bindable var keyboard: KeyboardController
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var textBuffer: String = ""
    @State private var sendReturnWithText: Bool = false
    @FocusState private var isTextFieldFocused: Bool

    private struct KeyboardMetrics {
        let isPad: Bool
        let isCompactLandscape: Bool
        let numberKeyHeight: CGFloat
        let mainKeyHeight: CGFloat
        let actionKeyHeight: CGFloat
        let arrowKeyHeight: CGFloat
        let keySpacing: CGFloat
        let rowSpacing: CGFloat
        let sectionSpacing: CGFloat
        let horizontalPadding: CGFloat
        let verticalPadding: CGFloat
        let keyFontSize: CGFloat
        let modifierFontSize: CGFloat
        let utilityVerticalPadding: CGFloat
    }

    private var isPadLayout: Bool {
        horizontalSizeClass == .regular && verticalSizeClass == .regular
    }

    private var isCompactLandscape: Bool {
        verticalSizeClass == .compact
    }

    private func metrics(forAvailableHeight availableHeight: CGFloat? = nil) -> KeyboardMetrics {
        if isPadLayout {
            return KeyboardMetrics(
                isPad: true,
                isCompactLandscape: false,
                numberKeyHeight: 54,
                mainKeyHeight: 64,
                actionKeyHeight: 58,
                arrowKeyHeight: 48,
                keySpacing: 8,
                rowSpacing: 8,
                sectionSpacing: 7,
                horizontalPadding: 14,
                verticalPadding: 14,
                keyFontSize: 22,
                modifierFontSize: 20,
                utilityVerticalPadding: 7
            )
        }

        if isCompactLandscape {
            let verticalPadding: CGFloat = 6
            let sectionSpacing: CGFloat = 4
            let rowSpacing: CGFloat = 4
            let utilityVerticalPadding: CGFloat = 4
            // Chrome overhead: top/bottom padding (12) + modeHeader (~26) + utilityStrip (~22)
            // + outer VStack gaps (12) + keyRows gaps (12) + bottomAction gap (4) = 88pt
            let chromeHeight: CGFloat = 88
            let usableForRows = max(145, (availableHeight ?? 300) - chromeHeight)
            // 4 full-height rows (3 letter/symbol rows + action row) + 2 slightly shorter rows (numbers + arrows)
            let unit = usableForRows / 5.65
            let mainHeight = min(40, max(25, floor(unit)))
            let smallHeight = min(34, max(22, floor(unit * 0.82)))
            let keyFont: CGFloat = mainHeight <= 29 ? 14 : 15

            return KeyboardMetrics(
                isPad: false,
                isCompactLandscape: true,
                numberKeyHeight: smallHeight,
                mainKeyHeight: mainHeight,
                actionKeyHeight: mainHeight,
                arrowKeyHeight: smallHeight,
                keySpacing: 4,
                rowSpacing: rowSpacing,
                sectionSpacing: sectionSpacing,
                horizontalPadding: 8,
                verticalPadding: verticalPadding,
                keyFontSize: keyFont,
                modifierFontSize: keyFont,
                utilityVerticalPadding: utilityVerticalPadding
            )
        }

        return KeyboardMetrics(
            isPad: false,
            isCompactLandscape: false,
            numberKeyHeight: 36,
            mainKeyHeight: 40,
            actionKeyHeight: 40,
            arrowKeyHeight: 34,
            keySpacing: 4,
            rowSpacing: 6,
            sectionSpacing: 7,
            horizontalPadding: 8,
            verticalPadding: 10,
            keyFontSize: 16,
            modifierFontSize: 16,
            utilityVerticalPadding: 7
        )
    }

    private var isShiftActive: Bool {
        keyboard.state(for: .shift) != .inactive
    }

    var body: some View {
        Group {
            if isCompactLandscape {
                GeometryReader { geometry in
                    keyboardCard(metrics: metrics(forAvailableHeight: geometry.size.height))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
            } else {
                keyboardCard(metrics: metrics())
            }
        }
        .onChange(of: keyboard.inputMode) { _, newMode in
            if newMode == .textEntry {
                keyboard.releaseAllModifiers()
                isTextFieldFocused = true
            } else {
                isTextFieldFocused = false
            }
        }
    }

    private func keyboardCard(metrics: KeyboardMetrics) -> some View {
        VStack(spacing: metrics.sectionSpacing) {
            modeHeaderBar(metrics: metrics)

            if keyboard.inputMode == .keyEvents {
                utilityStripBar(metrics: metrics)
                keyRowsSection(metrics: metrics)
                bottomActionRow(metrics: metrics)
            } else {
                textEntryModePanel
            }
        }
        .padding(.horizontal, metrics.horizontalPadding)
        .padding(.vertical, metrics.verticalPadding)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemBackground).opacity(0.95), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: - Mode Switcher & Modifier Status

    private func modeHeaderBar(metrics: KeyboardMetrics) -> some View {
        HStack(spacing: 8) {
            Picker("Input Mode", selection: $keyboard.inputMode) {
                ForEach(KeyboardInputMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .controlSize(metrics.isCompactLandscape ? .small : .regular)
            .frame(maxWidth: metrics.isCompactLandscape ? 185 : 210)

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
                        .padding(.vertical, metrics.isCompactLandscape ? 3 : 4)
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
                        .padding(.vertical, metrics.isCompactLandscape ? 4 : 5)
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
                    .frame(width: metrics.isCompactLandscape ? 24 : 28, height: metrics.isCompactLandscape ? 24 : 28)
                    .background(Color(.tertiarySystemFill), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss Keyboard")
        }
    }

    // MARK: - Utility Bar (Shortcuts / F1–F12 / Navigation)

    private func utilityStripBar(metrics: KeyboardMetrics) -> some View {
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
                                .padding(.horizontal, metrics.isCompactLandscape ? 8 : 10)
                                .padding(.vertical, metrics.utilityVerticalPadding)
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
                                .padding(.horizontal, metrics.isCompactLandscape ? 8 : 10)
                                .padding(.vertical, metrics.utilityVerticalPadding)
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
                                .padding(.horizontal, metrics.isCompactLandscape ? 9 : 11)
                                .padding(.vertical, metrics.utilityVerticalPadding)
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

    private func keyRowsSection(metrics: KeyboardMetrics) -> some View {
        VStack(spacing: metrics.rowSpacing) {
            // Number row always accessible for Mac shortcuts and numeric entry
            HStack(spacing: metrics.keySpacing) {
                ForEach(KeyboardLayoutCatalog.numberRow(for: viewModel.settings.keyboardLayout)) { spec in
                    keyButton(for: spec, height: metrics.numberKeyHeight, metrics: metrics)
                }
            }

            if keyboard.isSymbolsLayerActive {
                ForEach(Array(KeyboardLayoutCatalog.symbolRows(for: viewModel.settings.keyboardLayout).enumerated()), id: \.offset) { _, row in
                    HStack(spacing: metrics.keySpacing) {
                        ForEach(row) { spec in
                            keyButton(for: spec, height: metrics.mainKeyHeight, metrics: metrics)
                        }
                    }
                }
            } else {
                let rows = KeyboardLayoutCatalog.letterRows(for: viewModel.settings.keyboardLayout)
                // Row 1 (QWERTYUIOP)
                HStack(spacing: metrics.keySpacing) {
                    ForEach(rows[0]) { spec in
                        keyButton(for: spec, height: metrics.mainKeyHeight, metrics: metrics)
                    }
                }

                // Row 2 (ASDFGHJKL)
                HStack(spacing: metrics.keySpacing) {
                    ForEach(rows[1]) { spec in
                        keyButton(for: spec, height: metrics.mainKeyHeight, metrics: metrics)
                    }
                }
                .padding(.horizontal, rows[1].count < 10 ? (metrics.isPad ? 26 : 14) : 0)

                // Row 3 (Shift + ZXCVBNM + Delete)
                HStack(spacing: metrics.keySpacing) {
                    ModifierKeyButton(
                        symbol: "⇧",
                        label: nil,
                        state: keyboard.state(for: .shift),
                        width: metrics.isPad ? 96 : 44,
                        height: metrics.mainKeyHeight,
                        fontSize: metrics.modifierFontSize,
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
                        keyButton(for: spec, height: metrics.mainKeyHeight, metrics: metrics)
                    }

                    RepeatableKeyButton(
                        systemImage: "delete.left",
                        width: metrics.isPad ? 96 : 44,
                        height: metrics.mainKeyHeight,
                        iconSize: metrics.isPad ? 20 : 15,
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

    private func bottomActionRow(metrics: KeyboardMetrics) -> some View {
        VStack(spacing: metrics.rowSpacing) {
            HStack(spacing: metrics.isPad ? 7 : 5) {
                // Symbols / ABC layer toggle
                Button {
                    viewModel.haptics.selectionTick(enabled: viewModel.settings.keyboardHapticsEnabled)
                    keyboard.isSymbolsLayerActive.toggle()
                } label: {
                    Text(keyboard.isSymbolsLayerActive ? "ABC" : "#+=")
                        .font(.system(size: metrics.isPad ? 16 : 12, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: metrics.isPad ? 86 : 42, height: metrics.actionKeyHeight)
                        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                modifierButton(symbol: "⌃", modifier: .control, width: metrics.isPad ? 76 : 38, metrics: metrics)
                modifierButton(symbol: "⌥", modifier: .option, width: metrics.isPad ? 76 : 38, metrics: metrics)
                modifierButton(symbol: "⌘", modifier: .command, width: metrics.isPad ? 86 : 42, metrics: metrics)

                // Space bar
                Button {
                    viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                    keyboard.tapKey(.space)
                } label: {
                    Text("space")
                        .font(.system(size: metrics.isPad ? 18 : 14, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity)
                        .frame(height: metrics.actionKeyHeight)
                        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                // Return key
                Button {
                    viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                    keyboard.tapKey(.returnKey)
                } label: {
                    Image(systemName: "return")
                        .font(.system(size: metrics.isPad ? 20 : 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: metrics.isPad ? 118 : 56, height: metrics.actionKeyHeight)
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
                        .padding(.horizontal, metrics.isPad ? 14 : 10)
                        .frame(height: metrics.arrowKeyHeight)
                        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)

                if keyboard.isSymbolsLayerActive {
                    RepeatableKeyButton(
                        systemImage: "delete.left",
                        width: metrics.isPad ? 58 : 44,
                        height: metrics.arrowKeyHeight,
                        repeatEnabled: viewModel.settings.keyRepeatEnabled,
                        onTrigger: {
                            viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                            keyboard.tapKey(.delete)
                        }
                    )
                }

                Spacer()

                HStack(spacing: metrics.isPad ? 6 : 5) {
                    RepeatableKeyButton(
                        systemImage: "chevron.left",
                        width: metrics.isPad ? 54 : 42,
                        height: metrics.arrowKeyHeight,
                        repeatEnabled: viewModel.settings.keyRepeatEnabled,
                        onTrigger: {
                            viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                            keyboard.tapKey(.leftArrow)
                        }
                    )
                    RepeatableKeyButton(
                        systemImage: "chevron.up",
                        width: metrics.isPad ? 54 : 42,
                        height: metrics.arrowKeyHeight,
                        repeatEnabled: viewModel.settings.keyRepeatEnabled,
                        onTrigger: {
                            viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                            keyboard.tapKey(.upArrow)
                        }
                    )
                    RepeatableKeyButton(
                        systemImage: "chevron.down",
                        width: metrics.isPad ? 54 : 42,
                        height: metrics.arrowKeyHeight,
                        repeatEnabled: viewModel.settings.keyRepeatEnabled,
                        onTrigger: {
                            viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
                            keyboard.tapKey(.downArrow)
                        }
                    )
                    RepeatableKeyButton(
                        systemImage: "chevron.right",
                        width: metrics.isPad ? 54 : 42,
                        height: metrics.arrowKeyHeight,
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

    private func keyButton(for spec: VirtualKeySpec, height: CGFloat, metrics: KeyboardMetrics) -> some View {
        let displayText = (isShiftActive ? spec.shiftedLabel : nil) ?? spec.label
        return Button {
            viewModel.haptics.keyPress(enabled: viewModel.settings.keyboardHapticsEnabled)
            keyboard.tapKey(spec.keyCode, extraModifiers: spec.extraModifiers)
        } label: {
            Text(displayText)
                .font(.system(size: metrics.keyFontSize, weight: .medium))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: metrics.isPad ? 10 : 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: metrics.isPad ? 10 : 8, style: .continuous)
                        .stroke(Color.primary.opacity(0.06), lineWidth: 0.75)
                )
        }
        .buttonStyle(KeyCapPressStyle())
    }

    private func modifierButton(symbol: String, modifier: ModifierFlags, width: CGFloat, metrics: KeyboardMetrics) -> some View {
        ModifierKeyButton(
            symbol: symbol,
            label: nil,
            state: keyboard.state(for: modifier),
            width: width,
            height: metrics.actionKeyHeight,
            fontSize: metrics.modifierFontSize,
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
