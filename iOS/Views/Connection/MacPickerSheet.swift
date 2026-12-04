import SwiftUI

struct MacPickerSheet: View {
    @Bindable var viewModel: PocketPointerViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var manualHost: String = ""
    @State private var manualPort: String = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if viewModel.browser.discoveredMacs.isEmpty {
                        VStack(spacing: 12) {
                            ProgressView()
                            Text("Searching for Macs on Wi-Fi…")
                                .font(.subheadline.weight(.medium))
                            Text("Make sure PocketPointer Mac is running on your MacBook and both devices are on the same Wi-Fi network.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    } else {
                        ForEach(viewModel.browser.discoveredMacs) { mac in
                            Button {
                                viewModel.connect(to: mac)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "laptopcomputer")
                                        .font(.title3)
                                        .foregroundStyle(Color.accentColor)
                                        .frame(width: 32)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(mac.displayName)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.primary)

                                        HStack(spacing: 6) {
                                            if isPaired(mac) {
                                                Label("Paired", systemImage: "checkmark.shield.fill")
                                                    .font(.caption2)
                                                    .foregroundStyle(.green)
                                            } else {
                                                Text("Requires 6-digit pairing code")
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                    }

                                    Spacer()

                                    if viewModel.client.connectedMacID == mac.macID && viewModel.client.connectionState.isConnected {
                                        Text("Connected")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.green)
                                    } else {
                                        Image(systemName: "chevron.right")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                } header: {
                    Text("Available Macs")
                } footer: {
                    Text("Discovery uses Bonjour (\(PocketPointerProtocol.bonjourServiceType)) over your local Wi-Fi network. No internet or cloud account is used.")
                }

                Section {
                    HStack {
                        TextField("Mac IP or Hostname (e.g. 192.168.1.20)", text: $manualHost)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                    }
                    HStack {
                        TextField("Port (shown in Mac menu bar)", text: $manualPort)
                            .keyboardType(.numberPad)
                        Spacer()
                        Button("Connect") {
                            if let port = UInt16(manualPort.trimmingCharacters(in: .whitespaces)) {
                                viewModel.client.connectDirect(host: manualHost, port: port)
                                dismiss()
                            }
                        }
                        .disabled(manualHost.trimmingCharacters(in: .whitespaces).isEmpty || UInt16(manualPort) == nil)
                    }
                } header: {
                    Text("Manual Local Connection")
                } footer: {
                    Text("Optional fallback if your Wi-Fi router blocks Bonjour discovery. Still requires 6-digit pairing.")
                }

                if let error = viewModel.browser.browserError ?? viewModel.client.lastError {
                    Section("Diagnostics") {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
            }
            .navigationTitle("Connect to Mac")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Refresh") {
                        viewModel.browser.refresh()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func isPaired(_ mac: DiscoveredMac) -> Bool {
        let pairedIDs = Set(viewModel.client.pairedMacs.map(\.id))
        return pairedIDs.contains(mac.id) || (mac.macID.map { pairedIDs.contains($0) } ?? false)
    }
}
