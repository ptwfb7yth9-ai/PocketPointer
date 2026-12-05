import SwiftUI

struct SettingsView: View {
    @Bindable var viewModel: PocketPointerViewModel
    @Bindable var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @State private var confirmForgetAll = false

    init(viewModel: PocketPointerViewModel) {
        self.viewModel = viewModel
        self.settings = viewModel.settings
    }

    var body: some View {
        NavigationStack {
            Form {
                trackpadSection
                oneFingerScrollBarSection
                gesturesSection
                keyboardSection
                connectionSection
                appearanceSection
                privacyAboutSection
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        viewModel.syncClientSettings()
                        dismiss()
                    }
                }
            }
            .confirmationDialog(
                "Forget All Paired Macs?",
                isPresented: $confirmForgetAll,
                titleVisibility: .visible
            ) {
                Button("Forget All Macs", role: .destructive) {
                    viewModel.client.forgetAllPairedMacs()
                    viewModel.settings.preferredMacID = nil
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You will need to enter a new 6-digit pairing code the next time you connect.")
            }
        }
    }

    // MARK: - Trackpad

    private var trackpadSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Tracking Sensitivity")
                    Spacer()
                    Text(String(format: "%.2fx", viewModel.settings.trackingSensitivity))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $settings.trackingSensitivity, in: 0.4...3.0, step: 0.05)
            }

            Picker("Acceleration", selection: $settings.accelerationMode) {
                ForEach(TrackingAccelerationMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Scroll Sensitivity")
                    Spacer()
                    Text(String(format: "%.2fx", viewModel.settings.scrollSensitivity))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $settings.scrollSensitivity, in: 0.4...3.0, step: 0.05)
            }

            Toggle("Natural Scrolling", isOn: $settings.naturalScrolling)
            Toggle("Tap to Click", isOn: $settings.tapToClick)
            Toggle("Show Middle-Click Button", isOn: $settings.showMiddleClickButton)
            Toggle("Trackpad Haptic Feedback", isOn: $settings.trackpadHapticsEnabled)
        } header: {
            Text("Trackpad")
        } footer: {
            Text(viewModel.settings.accelerationMode.detail)
        }
    }

    // MARK: - One-Finger Scroll Bar

    private var oneFingerScrollBarSection: some View {
        Section {
            Toggle("Show One-Finger Scroll Bar", isOn: $settings.oneFingerScrollBarEnabled)

            LabeledContent("Position") {
                Picker("Scroll Bar Position", selection: $settings.oneFingerScrollBarSide) {
                    ForEach(ScrollStripSide.allCases) { side in
                        Text(side.displayName).tag(side)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 160)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Scroll Bar Sensitivity")
                    Spacer()
                    Text(String(format: "%.2fx", viewModel.settings.oneFingerScrollSensitivity))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $settings.oneFingerScrollSensitivity, in: 0.3...4.0, step: 0.05)
            }
        } header: {
            Text("One-Finger Scroll Bar")
        } footer: {
            Text("Adds a vertical edge strip for smooth single-finger scrolling that follows your finger speed and respects Natural Scrolling. Automatically hides while the keyboard is open.")
        }
    }

    // MARK: - Gestures

    private var gesturesSection: some View {
        Section {
            Toggle("Two-Finger Pinch to Zoom", isOn: $settings.pinchToZoomEnabled)
            Toggle("Two-Finger Double-Tap Action", isOn: $settings.twoFingerDoubleTapEnabled)

            if viewModel.settings.twoFingerDoubleTapEnabled {
                Picker("Double-Tap Action", selection: $settings.twoFingerDoubleTapAction) {
                    ForEach(SystemAction.allCases) { action in
                        Text(action.displayName).tag(action)
                    }
                }
            }

            Picker("3-Finger Swipe Left", selection: $settings.threeFingerSwipeLeftAction) {
                ForEach(SystemAction.allCases) { action in
                    Text(action.displayName).tag(action)
                }
            }

            Picker("3-Finger Swipe Right", selection: $settings.threeFingerSwipeRightAction) {
                ForEach(SystemAction.allCases) { action in
                    Text(action.displayName).tag(action)
                }
            }

            Picker("3-Finger Swipe Up", selection: $settings.threeFingerSwipeUpAction) {
                ForEach(SystemAction.allCases) { action in
                    Text(action.displayName).tag(action)
                }
            }

            Picker("3-Finger Swipe Down", selection: $settings.threeFingerSwipeDownAction) {
                ForEach(SystemAction.allCases) { action in
                    Text(action.displayName).tag(action)
                }
            }

            Button("Reset Trackpad & Gesture Defaults") {
                viewModel.settings.resetTrackpadDefaults()
            }
        } header: {
            Text("Multitouch Gestures")
        }
    }

    // MARK: - Keyboard

    private var keyboardSection: some View {
        Section {
            Picker("Keyboard Layout", selection: $settings.keyboardLayout) {
                ForEach(KeyboardLayoutOption.allCases) { layout in
                    Text(layout.displayName).tag(layout)
                }
            }

            Picker("Modifier Keys", selection: $settings.modifierBehavior) {
                ForEach(ModifierBehaviorOption.allCases) { behavior in
                    Text(behavior.displayName).tag(behavior)
                }
            }
            .onChange(of: viewModel.settings.modifierBehavior) { _, _ in
                viewModel.syncClientSettings()
            }

            Toggle("Key Repeat (Delete & Arrows)", isOn: $settings.keyRepeatEnabled)
            Toggle("Keyboard Haptic Feedback", isOn: $settings.keyboardHapticsEnabled)
        } header: {
            Text("Virtual Keyboard")
        } footer: {
            Text("In One-Shot + Double-Tap Lock mode, tap a modifier once for the next key, or double-tap / long-press to lock it down.")
        }
    }

    // MARK: - Connection & Pairing

    private var connectionSection: some View {
        Section {
            Toggle("Automatically Reconnect", isOn: $settings.autoReconnect)
                .onChange(of: viewModel.settings.autoReconnect) { _, _ in
                    viewModel.syncClientSettings()
                }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Connection Timeout")
                    Spacer()
                    Text("\(Int(viewModel.settings.connectionTimeoutSeconds)) s")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $settings.connectionTimeoutSeconds, in: 5...30, step: 1)
                    .onChange(of: viewModel.settings.connectionTimeoutSeconds) { _, _ in
                        viewModel.syncClientSettings()
                    }
            }

            if !viewModel.client.pairedMacs.isEmpty {
                Picker("Preferred Mac", selection: preferredMacBinding) {
                    Text("Any Paired Mac").tag(String?.none)
                    ForEach(viewModel.client.pairedMacs) { mac in
                        Text(mac.name).tag(Optional(mac.id))
                    }
                }

                ForEach(viewModel.client.pairedMacs) { mac in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(mac.name)
                                .font(.body)
                            Text("Paired \(mac.pairedAt.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Forget", role: .destructive) {
                            viewModel.client.forgetPairedMac(id: mac.id)
                            if viewModel.settings.preferredMacID == mac.id {
                                viewModel.settings.preferredMacID = nil
                            }
                        }
                        .font(.caption.weight(.semibold))
                    }
                }

                Button("Forget All Paired Macs", role: .destructive) {
                    confirmForgetAll = true
                }
            } else {
                Text("No paired Macs stored in Keychain.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Connection & Pairing")
        }
    }

    // MARK: - Appearance

    private var appearanceSection: some View {
        Section("Appearance") {
            Picker("Theme", selection: $settings.appearanceMode) {
                ForEach(AppAppearanceMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }

            Picker("Trackpad Controls", selection: $settings.trackpadStyle) {
                ForEach(TrackpadDensityStyle.allCases) { style in
                    Text(style.displayName).tag(style)
                }
            }

            Toggle("Interface Haptics", isOn: $settings.interfaceHapticsEnabled)
        }
    }

    // MARK: - Privacy & About

    private var privacyAboutSection: some View {
        Section {
            LabeledContent("Network Mode", value: "Local Wi-Fi Only")
            LabeledContent("Pairing Security", value: "Curve25519 + Keychain")
            LabeledContent("Protocol Version", value: "v\(PocketPointerProtocol.currentVersion)")
            LabeledContent("Analytics & Cloud", value: "None")
        } header: {
            Text("Privacy & Architecture")
        } footer: {
            Text("PocketPointer never stores typed text or sends data outside your local Wi-Fi network.")
        }
    }

    private var preferredMacBinding: Binding<String?> {
        Binding(
            get: { viewModel.settings.preferredMacID },
            set: { newValue in
                viewModel.settings.preferredMacID = newValue
                viewModel.syncClientSettings()
            }
        )
    }
}
