import SwiftUI

struct CollapsibleControlStripView: View {
    @Bindable var viewModel: PocketPointerViewModel

    var body: some View {
        VStack(spacing: 8) {
            Button {
                viewModel.haptics.selectionTick(enabled: viewModel.settings.interfaceHapticsEnabled)
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    viewModel.isControlStripExpanded.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                    Text("Media & Mac Controls")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)

                    Spacer()

                    if !viewModel.isControlStripExpanded {
                        HStack(spacing: 10) {
                            Image(systemName: "speaker.wave.2.fill")
                            Image(systemName: "playpause.fill")
                            Image(systemName: "sun.max.fill")
                            Image(systemName: "rectangle.3.group")
                        }
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    }

                    Image(systemName: viewModel.isControlStripExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if viewModel.isControlStripExpanded {
                VStack(spacing: 8) {
                    // Row 1: Media & Display
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            controlButton(icon: "speaker.slash.fill", label: "Mute") {
                                viewModel.triggerMedia(.mute)
                            }
                            controlButton(icon: "speaker.wave.1.fill", label: "Vol -") {
                                viewModel.triggerMedia(.volumeDown)
                            }
                            controlButton(icon: "speaker.wave.3.fill", label: "Vol +") {
                                viewModel.triggerMedia(.volumeUp)
                            }

                            dividerBar

                            controlButton(icon: "backward.fill", label: "Prev") {
                                viewModel.triggerMedia(.previousTrack)
                            }
                            controlButton(icon: "playpause.fill", label: "Play") {
                                viewModel.triggerMedia(.playPause)
                            }
                            controlButton(icon: "forward.fill", label: "Next") {
                                viewModel.triggerMedia(.nextTrack)
                            }

                            dividerBar

                            controlButton(icon: "sun.min.fill", label: "Dim") {
                                viewModel.triggerMedia(.brightnessDown)
                            }
                            controlButton(icon: "sun.max.fill", label: "Bright") {
                                viewModel.triggerMedia(.brightnessUp)
                            }
                        }
                        .padding(.horizontal, 10)
                    }

                    // Row 2: macOS Workspace Controls
                    HStack(spacing: 7) {
                        workspaceButton(icon: "rectangle.3.group", label: "Mission") {
                            viewModel.triggerSystemAction(.missionControl)
                        }
                        workspaceButton(icon: "square.stack.3d.forward.dottedline", label: "Apps") {
                            viewModel.triggerSystemAction(.appSwitcherNext)
                        }
                        workspaceButton(icon: "menubar.dock.rectangle", label: "Desktop") {
                            viewModel.triggerSystemAction(.showDesktop)
                        }
                        workspaceButton(icon: "magnifyingglass", label: "Spotlight") {
                            viewModel.triggerSystemAction(.spotlight)
                        }
                    }
                    .padding(.horizontal, 10)
                }
                .padding(.bottom, 10)
                .opacity(viewModel.client.connectionState.isConnected ? 1.0 : 0.45)
                .disabled(!viewModel.client.connectionState.isConnected)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(Color(.secondarySystemBackground).opacity(0.85), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }

    private var dividerBar: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.1))
            .frame(width: 1, height: 24)
            .padding(.horizontal, 2)
    }

    private func controlButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                Text(label)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary)
            .frame(width: 50, height: 42)
            .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func workspaceButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text(label)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
