import SwiftUI

struct MacSettingsWindowView: View {
    @Bindable var model: MacAppModel

    var body: some View {
        TabView {
            generalTab
                .tabItem { Label("General", systemImage: "gearshape") }

            pairedDevicesTab
                .tabItem { Label("Paired Devices", systemImage: "iphone.and.arrow.forward") }

            permissionsTab
                .tabItem { Label("Permissions", systemImage: "hand.raised.fill") }
        }
        .padding(20)
        .frame(width: 480, height: 340)
    }

    private var generalTab: some View {
        Form {
            Section("Server") {
                LabeledContent("Status") {
                    Text(model.serverSnapshot.isRunning ? "Running" : "Stopped")
                        .foregroundStyle(model.serverSnapshot.isRunning ? .green : .secondary)
                }

                LabeledContent("Bonjour Service") {
                    Text(PocketPointerProtocol.bonjourServiceType)
                        .font(.body.monospaced())
                }

                LabeledContent("Port") {
                    Text(model.serverSnapshot.port.map(String.init) ?? "Not listening")
                        .font(.body.monospacedDigit())
                }

                LabeledContent("Protocol Version") {
                    Text("v\(PocketPointerProtocol.currentVersion)")
                }

                HStack {
                    Spacer()
                    Button(model.serverSnapshot.isRunning ? "Stop Server" : "Start Server") {
                        model.toggleServer()
                    }
                }
            }

            Section("Startup") {
                Toggle("Launch PocketPointer Mac at login", isOn: $model.launchAtLogin)
                if let error = model.launchAtLoginError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var pairedDevicesTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Trusted iPhones")
                .font(.headline)

            if model.pairedDevices.isEmpty {
                ContentUnavailableView(
                    "No Paired Devices",
                    systemImage: "iphone.slash",
                    description: Text("Open PocketPointer on your iPhone over the same Wi-Fi network to pair.")
                )
            } else {
                List {
                    ForEach(model.pairedDevices) { device in
                        HStack {
                            Image(systemName: "iphone")
                                .foregroundStyle(.blue)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(device.name)
                                    .font(.body.weight(.medium))
                                Text("Last connected \(device.lastConnectedAt.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Unpair", role: .destructive) {
                                model.revokePairedDevice(device)
                            }
                            .controlSize(.small)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .listStyle(.inset)
            }
        }
    }

    private var permissionsTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: model.permissionManager.isGranted ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.title2)
                    .foregroundStyle(model.permissionManager.isGranted ? .green : .orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Accessibility Permission")
                        .font(.headline)
                    Text(model.permissionManager.isGranted
                         ? "Granted — PocketPointer can control your cursor and keyboard."
                         : "Not granted — remote mouse and keyboard events are currently blocked by macOS.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("How to enable manually:")
                    .font(.subheadline.weight(.semibold))
                Text("1. Click \"Open System Settings\" below.")
                Text("2. Go to Privacy & Security → Accessibility.")
                Text("3. Toggle on PocketPointer Mac (or click + and add it).")
                Text("4. If you rebuilt the app in Xcode, toggle it off and back on.")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Spacer()

            HStack {
                Button("Request Prompt") {
                    model.permissionManager.requestPermissionPrompt()
                }
                Button("Open System Settings") {
                    model.permissionManager.openAccessibilitySettings()
                }
                .buttonStyle(.borderedProminent)
                Spacer()
                Button("Refresh") {
                    model.permissionManager.refreshStatus()
                }
            }
        }
    }
}

struct PairingWindowView: View {
    @Bindable var model: MacAppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            if let pending = model.activePendingPairing {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(.blue)

                Text("Pair with \(pending.clientName)")
                    .font(.title2.bold())

                Text("Enter this 6-digit pairing code on your iPhone to establish a trusted local connection.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Text(pending.formattedCode)
                    .font(.system(size: 40, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))

                HStack {
                    Button("Decline", role: .destructive) {
                        model.denyPendingPairing()
                        dismiss()
                    }
                }
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(.green)

                Text("Pairing Complete")
                    .font(.title3.bold())

                Button("Close") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(28)
        .frame(width: 360)
    }
}
