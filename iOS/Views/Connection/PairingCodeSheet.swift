import SwiftUI

struct PairingCodeSheet: View {
    let challenge: ActivePairingChallenge
    let onSubmit: (String) -> Void
    let onCancel: () -> Void

    @State private var code: String = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(Color.accentColor)
                    .padding(.top, 12)

                VStack(spacing: 6) {
                    Text("Pair with \(challenge.macName)")
                        .font(.title3.bold())
                    Text("Enter the 6-digit pairing code displayed on your Mac.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                TextField("000 000", text: $code)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 36, weight: .bold, design: .monospaced))
                    .focused($isFocused)
                    .padding(.vertical, 14)
                    .padding(.horizontal, 20)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .onChange(of: code) { _, newValue in
                        let filtered = String(newValue.filter(\.isNumber).prefix(6))
                        if filtered != newValue {
                            code = filtered
                        }
                        if filtered.count == 6 {
                            onSubmit(filtered)
                        }
                    }

                if let error = challenge.errorMessage {
                    Label(error, systemImage: "exclamationmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                }

                Button {
                    onSubmit(code)
                } label: {
                    Text("Pair Device")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .disabled(code.count != 6)

                Spacer()
            }
            .padding(24)
            .navigationTitle("Security Pairing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
            }
            .onAppear {
                isFocused = true
            }
        }
        .interactiveDismissDisabled()
        .presentationDetents([.medium])
    }
}
