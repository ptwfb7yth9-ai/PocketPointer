import SwiftUI

struct ConnectionHeaderView: View {
    @Bindable var viewModel: PocketPointerViewModel
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var isCompactLandscape: Bool {
        verticalSizeClass == .compact
    }

    var body: some View {
        HStack(spacing: 10) {
            Button {
                viewModel.haptics.selectionTick(enabled: viewModel.settings.interfaceHapticsEnabled)
                viewModel.showMacPickerSheet = true
            } label: {
                HStack(spacing: 9) {
                    statusDot
                    VStack(alignment: .leading, spacing: 1) {
                        Text(primaryTitle)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(secondarySubtitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            if viewModel.client.connectionState.isConnected {
                if let transport = viewModel.client.activeTransport {
                    transportPill(transport)
                }
                if let latency = viewModel.client.latencyMs {
                    latencyPill(ms: latency)
                }
            }

            Button {
                viewModel.handleHeaderConnectionAction()
            } label: {
                Text(viewModel.client.connectionState.isConnected ? "Disconnect" : "Connect")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        viewModel.client.connectionState.isConnected
                        ? Color.red.opacity(0.16)
                        : Color.accentColor.opacity(0.2),
                        in: Capsule()
                    )
                    .foregroundStyle(
                        viewModel.client.connectionState.isConnected ? Color.red : Color.accentColor
                    )
            }
            .buttonStyle(.plain)

            Button {
                viewModel.haptics.selectionTick(enabled: viewModel.settings.interfaceHapticsEnabled)
                viewModel.showSettingsSheet = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: isCompactLandscape ? 14 : 16, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: isCompactLandscape ? 30 : 34, height: isCompactLandscape ? 30 : 34)
                    .background(Color(.secondarySystemFill), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, isCompactLandscape ? 5 : 8)
        .background(Color(.secondarySystemBackground).opacity(0.85), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }

    private var statusDot: some View {
        ZStack {
            Circle()
                .fill(statusColor.opacity(0.24))
                .frame(width: 18, height: 18)
                .scaleEffect(isBusyState ? 1.18 : 1.0)
                .animation(
                    isBusyState ? .easeInOut(duration: 0.9).repeatForever(autoreverses: true) : .default,
                    value: isBusyState
                )
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)
        }
    }

    private var isBusyState: Bool {
        switch viewModel.client.connectionState {
        case .searching, .connecting, .awaitingPairing:
            return true
        default:
            return false
        }
    }

    private var statusColor: Color {
        switch viewModel.client.connectionState {
        case .connected: return .green
        case .connecting, .awaitingPairing, .searching, .busy: return .orange
        case .connectionLost: return .red
        case .disconnected: return .secondary
        }
    }

    private var primaryTitle: String {
        if let macName = viewModel.client.connectionState.macName {
            return macName
        }
        if viewModel.browser.isSearching && viewModel.client.connectionState == .disconnected {
            return viewModel.browser.discoveredMacs.isEmpty ? "Searching for Mac…" : "Select a Mac"
        }
        return "No Mac Connected"
    }

    private var secondarySubtitle: String {
        switch viewModel.client.connectionState {
        case .disconnected:
            let count = viewModel.browser.discoveredMacs.count
            return count > 0 ? "\(count) Mac\(count == 1 ? "" : "s") found on Wi-Fi" : "Local Wi-Fi"
        case .searching:
            return "Searching local Wi-Fi…"
        case .connecting:
            return "Connecting…"
        case .awaitingPairing:
            return "Enter pairing code shown on Mac"
        case .connected:
            return "Connected"
        case .busy(_, let activeController):
            return "In use by \(activeController)"
        case .connectionLost(_, let reason):
            return reason ?? "Connection lost — reconnecting…"
        }
    }

    private func transportPill(_ transport: ConnectionTransport) -> some View {
        let tint: Color = transport == .usb ? .blue : .secondary
        return HStack(spacing: 4) {
            Image(systemName: transport.symbolName)
                .font(.system(size: 10, weight: .semibold))
            Text(transport.label)
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(tint.opacity(0.15), in: Capsule())
    }

    private func latencyPill(ms: Double) -> some View {
        let rounded = Int(ms.rounded())
        let tint: Color = ms < 15 ? .green : (ms < 40 ? .yellow : .orange)
        return HStack(spacing: 4) {
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 10, weight: .semibold))
            Text("\(rounded) ms")
                .font(.caption2.monospacedDigit().weight(.medium))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(tint.opacity(0.14), in: Capsule())
    }
}
