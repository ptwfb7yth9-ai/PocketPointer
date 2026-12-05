import SwiftUI

struct MainTrackpadView: View {
    @Bindable var viewModel: PocketPointerViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        ZStack {
            Color(.systemBackground)
                .ignoresSafeArea()

            VStack(spacing: isLandscape ? 6 : 10) {
                ConnectionHeaderView(viewModel: viewModel)

                if viewModel.client.connectionState.isConnected && !viewModel.client.macAccessibilityGranted {
                    accessibilityBanner
                } else if let errorBannerText = connectionErrorBannerText {
                    errorBanner(text: errorBannerText)
                }

                if !isLandscape || !viewModel.isKeyboardVisible {
                    CollapsibleControlStripView(viewModel: viewModel)
                }

                if isLandscape && viewModel.isKeyboardVisible {
                    HStack(spacing: 10) {
                        VStack(spacing: 6) {
                            trackpadContainer
                            MouseButtonsBar(viewModel: viewModel)
                        }
                        .frame(maxWidth: horizontalSizeClass == .regular ? 280 : 230, maxHeight: .infinity)

                        VirtualKeyboardView(viewModel: viewModel, keyboard: viewModel.keyboard)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity)
                } else {
                    trackpadAreaWithOptionalScrollBar

                    if viewModel.isKeyboardVisible {
                        VirtualKeyboardView(viewModel: viewModel, keyboard: viewModel.keyboard)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }

                    MouseButtonsBar(viewModel: viewModel)
                }
            }
            .padding(.horizontal, isLandscape ? 12 : 14)
            .padding(.top, isLandscape ? 4 : 6)
            .padding(.bottom, isLandscape ? 4 : 10)
        }
        .onAppear {
            viewModel.onAppear()
        }
        .onChange(of: viewModel.browser.discoveredMacs) { _, _ in
            viewModel.tryAutoConnect()
        }
        .onChange(of: viewModel.client.connectionState) { oldState, newState in
            if !oldState.isConnected && newState.isConnected {
                viewModel.haptics.notifySuccess(enabled: viewModel.settings.interfaceHapticsEnabled)
                if let macID = viewModel.client.connectedMacID {
                    viewModel.settings.preferredMacID = macID
                }
            } else if oldState.isConnected, case .connectionLost = newState {
                viewModel.releaseAnyHeldButtons()
                viewModel.keyboard.releaseAllModifiers()
                viewModel.haptics.notifyError(enabled: viewModel.settings.interfaceHapticsEnabled)
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            viewModel.onScenePhaseChanged(newPhase)
        }
        .sheet(isPresented: $viewModel.showMacPickerSheet) {
            MacPickerSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showSettingsSheet) {
            SettingsView(viewModel: viewModel)
        }
        .sheet(isPresented: pairingSheetBinding) {
            if let challenge = viewModel.client.activePairingChallenge {
                PairingCodeSheet(
                    challenge: challenge,
                    onSubmit: { code in
                        viewModel.client.submitPairingCode(code)
                    },
                    onCancel: {
                        viewModel.client.cancelPairing()
                    }
                )
            }
        }
    }

    private var isLandscape: Bool {
        verticalSizeClass == .compact
    }

    private var pairingSheetBinding: Binding<Bool> {
        Binding(
            get: { viewModel.client.activePairingChallenge != nil },
            set: { isPresented in
                if !isPresented {
                    viewModel.client.cancelPairing()
                }
            }
        )
    }

    private var connectionErrorBannerText: String? {
        if case .connectionLost(let macName, let reason) = viewModel.client.connectionState {
            return "Lost connection to \(macName)\(reason.map { ": \($0)" } ?? ".")"
        }
        return nil
    }

    private var accessibilityBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text("Enable Accessibility for PocketPointer Mac in macOS System Settings to allow cursor & keyboard input.")
                .font(.caption)
                .foregroundStyle(.primary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.orange.opacity(0.35), lineWidth: 1)
        )
    }

    private func errorBanner(text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.exclamationmark")
                .foregroundStyle(.red)
            Text(text)
                .font(.caption)
                .foregroundStyle(.primary)
                .lineLimit(2)
            Spacer(minLength: 4)
            Button("Retry") {
                viewModel.browser.refresh()
                viewModel.showMacPickerSheet = true
            }
            .font(.caption.weight(.semibold))
            .buttonStyle(.bordered)
            .controlSize(.mini)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.red.opacity(0.3), lineWidth: 1)
        )
    }

    private var shouldShowScrollBar: Bool {
        viewModel.settings.oneFingerScrollBarEnabled && !viewModel.isKeyboardVisible
    }

    private var trackpadAreaWithOptionalScrollBar: some View {
        HStack(spacing: 8) {
            if shouldShowScrollBar && viewModel.settings.oneFingerScrollBarSide == .left {
                VerticalScrollStripView(viewModel: viewModel)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }

            trackpadContainer

            if shouldShowScrollBar && viewModel.settings.oneFingerScrollBarSide == .right {
                VerticalScrollStripView(viewModel: viewModel)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: shouldShowScrollBar)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: viewModel.settings.oneFingerScrollBarSide)
    }

    private var trackpadContainer: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(.secondarySystemBackground).opacity(0.76))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(
                            viewModel.isScrollingActive
                            ? Color.accentColor.opacity(0.45)
                            : Color.primary.opacity(0.08),
                            lineWidth: viewModel.isScrollingActive ? 1.5 : 1
                        )
                )

            if !viewModel.client.connectionState.isConnected {
                VStack(spacing: 12) {
                    Image(systemName: disconnectedIcon)
                        .font(.system(size: 32, weight: .light))
                        .foregroundStyle(.tertiary)
                        .symbolEffect(.pulse, isActive: isConnectingOrSearching)

                    Text(disconnectedHeadline)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)

                    Text("1-finger move & tap • 2-finger scroll & right-click • 3-finger swipes")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)

                    if case .busy = viewModel.client.connectionState {
                        HStack(spacing: 10) {
                            Button("Take Over Control") {
                                viewModel.takeOverControl()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)

                            Button("Choose Mac") {
                                viewModel.showMacPickerSheet = true
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    } else {
                        Button("Choose Mac") {
                            viewModel.showMacPickerSheet = true
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
            } else {
                TrackpadSurfaceView(
                    configuration: viewModel.settings.gestureConfiguration,
                    isConnected: viewModel.client.connectionState.isConnected,
                    onCommands: { commands in
                        viewModel.handleTrackpadCommands(commands)
                    }
                )
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }

            // Top overlay: gesture toast + active scroll pill + subtle drag lock hint
            VStack {
                HStack {
                    if let toast = viewModel.gestureFeedbackToast {
                        Text(toast)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial, in: Capsule())
                            .transition(.opacity.combined(with: .scale(scale: 0.94)))
                    }

                    if viewModel.isLeftButtonHeld {
                        Label("Dragging", systemImage: "hand.pinch.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.accentColor, in: Capsule())
                            .transition(.opacity)
                    }

                    Spacer()

                    if viewModel.isScrollingActive {
                        Label("Scroll", systemImage: "arrow.up.and.down.and.arrow.left.and.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.accentColor.opacity(0.16), in: Capsule())
                            .transition(.opacity)
                    }
                }
                .padding(14)
                Spacer()
            }
            .allowsHitTesting(false)
            .animation(.easeOut(duration: 0.16), value: viewModel.isScrollingActive)
            .animation(.easeOut(duration: 0.16), value: viewModel.gestureFeedbackToast)
            .animation(.easeOut(duration: 0.14), value: viewModel.isLeftButtonHeld)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var isConnectingOrSearching: Bool {
        switch viewModel.client.connectionState {
        case .searching, .connecting, .awaitingPairing:
            return true
        case .disconnected:
            return viewModel.browser.isSearching
        case .connected, .busy, .connectionLost:
            return false
        }
    }

    private var disconnectedIcon: String {
        switch viewModel.client.connectionState {
        case .connectionLost: return "wifi.exclamationmark"
        case .connecting, .awaitingPairing: return "lock.shield"
        case .busy: return "lock.desktopcomputer"
        default: return "hand.draw"
        }
    }

    private var disconnectedHeadline: String {
        switch viewModel.client.connectionState {
        case .connecting(let name): return "Connecting to \(name)…"
        case .awaitingPairing(let name): return "Waiting for pairing with \(name)…"
        case .busy(let macName, let other): return "\(macName) is controlled by \(other)"
        case .connectionLost(let name, _): return "Reconnecting to \(name)…"
        default: return "Connect to your Mac to begin"
        }
    }
}
