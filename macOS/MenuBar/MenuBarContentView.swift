import SwiftUI

struct MenuBarContentView: View {
    @Bindable var model: MacAppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerSection

            if let pending = model.activePendingPairing {
                pairingBanner(pending)
            }

            if !model.permissionManager.isGranted {
                accessibilityWarningCard
            }

            connectionSection

            Divider()

            controlsSection
        }
        .padding(16)
        .frame(width: 360)
        .onReceive(NotificationCenter.default.publisher(for: .pocketPointerOpenPairingWindow)) { _ in
            openWindow(id: "pairing")
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
    }

    private var headerSection: some View {
        HStack(spacing: 10) {
            Image(systemName: model.connectedClientName != nil
                  ? "cursorarrow.click.2"
                  : "cursorarrow.motionlines")
                .font(.title2)
                .foregroundStyle(statusColor)

            VStack(alignment: .leading, spacing: 2) {
                Text("PocketPointer Mac")
                    .font(.headline)
                    .fixedSize(horizontal: true, vertical: false)
                HStack(spacing: 6) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 7, height: 7)
                    Text(statusSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            if let port = model.serverSnapshot.port {
                let badge = model.serverSnapshot.localIPAddress.map { "\($0):\(port)" } ?? ":\(port)"
                Text(badge)
                    .font(.caption2.monospacedDigit())
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.quaternary, in: Capsule())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func pairingBanner(_ prompt: PendingPairingPrompt) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Pairing Request", systemImage: "lock.shield.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.blue)

            Text("\"\(prompt.clientName)\" wants to pair with this Mac. Enter this code on your iPhone:")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(prompt.formattedCode)
                .font(.system(size: 28, weight: .bold, design: .monospaced))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))

            HStack {
                Button("Decline", role: .destructive) {
                    model.denyPendingPairing()
                }
                .controlSize(.small)

                Spacer()

                Button("Open Window") {
                    openWindow(id: "pairing")
                    NSApplication.shared.activate(ignoringOtherApps: true)
                }
                .controlSize(.small)
            }
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(.blue.opacity(0.35), lineWidth: 1)
        )
    }

    private var accessibilityWarningCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Accessibility Permission Required", systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)

            Text("macOS requires Accessibility access so PocketPointer can move your cursor and type on your behalf. If it is already toggled on, remove it (−) and re-add it after rebuilding.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button("Open Settings") {
                    model.permissionManager.openAccessibilitySettings()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button("Reveal App") {
                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                }
                .controlSize(.small)

                Button("Check") {
                    model.permissionManager.refreshStatus()
                }
                .controlSize(.small)
            }
        }
        .padding(10)
        .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(.orange.opacity(0.35), lineWidth: 1)
        )
    }

    private var connectionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let clientName = model.connectedClientName {
                HStack {
                    Label(clientName, systemImage: "iphone")
                        .font(.subheadline.weight(.medium))
                    if let transport = model.activeTransport {
                        Label(transport.label, systemImage: transport.symbolName)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(
                                (transport == .usb ? Color.blue : Color.green).opacity(0.16),
                                in: Capsule()
                            )
                            .foregroundStyle(transport == .usb ? Color.blue : Color.green)
                    }
                    Spacer()
                    Button("Disconnect") {
                        model.disconnectClient()
                    }
                    .controlSize(.small)
                }
            } else {
                HStack {
                    Label(
                        model.serverSnapshot.isRunning ? "Waiting for iPhone (Wi-Fi / USB)" : "Server stopped",
                        systemImage: model.usbSnapshot.attachedUSBDeviceCount > 0 ? "cable.connector" : "wifi"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    Spacer()
                }
            }

            if let error = model.serverSnapshot.lastError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                Label(
                    model.permissionManager.isGranted ? "Accessibility: Allowed" : "Accessibility: Missing",
                    systemImage: model.permissionManager.isGranted ? "checkmark.shield.fill" : "xmark.shield"
                )
                .font(.caption)
                .foregroundStyle(model.permissionManager.isGranted ? .green : .orange)
                Spacer()
            }
        }
    }

    private var controlsSection: some View {
        VStack(spacing: 6) {
            Button {
                model.toggleServer()
            } label: {
                Label(
                    model.serverSnapshot.isRunning ? "Stop Server" : "Start Server",
                    systemImage: model.serverSnapshot.isRunning ? "stop.circle" : "play.circle"
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .padding(.vertical, 4)

            Button {
                openWindow(id: "settings")
                NSApplication.shared.activate(ignoringOtherApps: true)
            } label: {
                Label("Settings & Paired Devices…", systemImage: "gearshape")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .padding(.vertical, 4)

            Divider()

            Button {
                model.prepareForTermination()
                NSApplication.shared.terminate(nil)
            } label: {
                HStack {
                    Label("Quit PocketPointer Mac", systemImage: "power")
                    Spacer()
                    Text("⌘Q")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            .padding(.vertical, 4)
        }
    }

    private var statusColor: Color {
        if model.connectedClientName != nil {
            return .green
        }
        return model.serverSnapshot.isRunning ? .blue : .secondary
    }

    private var statusSubtitle: String {
        if let name = model.connectedClientName {
            let mode = model.activeTransport.map { " via \($0.label)" } ?? ""
            return "Connected to \(name)\(mode)"
        }
        if model.serverSnapshot.isRunning {
            return model.usbSnapshot.attachedUSBDeviceCount > 0
                ? "Listening (Wi-Fi + USB ready)"
                : "Listening via Bonjour"
        }
        return "Server Stopped"
    }
}
