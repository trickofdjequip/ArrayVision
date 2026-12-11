import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @AppStorage("appearance") private var appearance = AppThemeMode.light.rawValue
    @StateObject private var updateChecker = UpdateChecker()

    private var shortVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    private var buildVersion: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header

                    updatesCard

                    infoCard(title: "Built with",
                             icon: "hammer",
                             tint: Theme.accentWarm) {
                        VStack(alignment: .leading, spacing: 9) {
                            toolRow(icon: "swift",
                                    text: "SwiftUI + SceneKit · XcodeGen")
                            toolRow(icon: "cylinder.split.1x2",
                                    text: "SQLite (ArrayCalc) · XML/AES (Soundvision) · Python")
                            toolRow(icon: "ruler",
                                    text: "CAD/DXF/DWG reference drawings")
                            toolRow(icon: "checkmark.seal",
                                    text: "Verified against d&b ArrayCalc and L-Acoustics Soundvision")
                        }
                    }

                    infoCard(title: "AI assistance",
                             icon: "sparkles",
                             tint: Theme.accent) {
                        VStack(alignment: .leading, spacing: 8) {
                            toolRow(icon: "cpu",
                                    text: "AI-assisted development: an autonomous OpenCode coding agent (Code Mode), powered by DeepSeek V4.1 Flash.")
                            toolRow(icon: "wand.and.stars",
                                    text: "Used for code generation, CAD/DXF geometry analysis, verification audits and interface work.")
                        }
                    }

                    infoCard(title: "Appearance",
                             icon: "sun.max",
                             tint: Theme.accent) {
                        Picker("Theme", selection: $appearance) {
                            ForEach(AppThemeMode.allCases) { mode in
                                Text(mode.title).tag(mode.rawValue)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    infoCard(title: "Privacy",
                             icon: "lock.shield",
                             tint: Theme.success) {
                        Text("Projects are read and rendered locally on your device. No accounts, no tracking, no analytics.")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.textSecondary)
                            .lineSpacing(2)
                    }

                    infoCard(title: "Scope",
                             icon: "info.circle",
                             tint: Theme.accentWarm) {
                        Text("ArrayVision focuses on geometry and aiming. It is not an SPL prediction tool and does not replace ArrayCalc or Soundvision. Speaker models are schematic.")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.textSecondary)
                            .lineSpacing(2)
                    }

                    infoCard(title: "Disclaimer",
                             icon: "exclamationmark.shield",
                             tint: Theme.danger) {
                        Text("ArrayVision is a non-commercial project, provided free of charge. Installing, signing, running, or otherwise using the app — and any changes made to your device — are entirely at your own risk. The author is not liable for damage, data loss, account restrictions, or any other consequences.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Theme.textSecondary)
                            .lineSpacing(2)
                    }

                    Text("ArrayVision is an independent viewer, not affiliated with d&b audiotechnik or L-Acoustics. Distributed under the MIT License.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.textTertiary)
                        .lineSpacing(2)

                    Text("Version \(shortVersion) (\(buildVersion))")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.textTertiary)
                }
                .padding(16)
                .padding(.bottom, 10)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .tint(Theme.accent)
        .task {
            await updateChecker.checkForUpdates()
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .fill(
                        LinearGradient(colors: [Theme.accent.opacity(0.30), Theme.accent.opacity(0.06)],
                                       startPoint: .topLeading,
                                       endPoint: .bottomTrailing)
                    )
                Image(systemName: "hifispeaker.2.fill")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(Theme.accent)
            }
            .frame(width: 64, height: 64)
            .overlay(
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .stroke(Theme.accent.opacity(0.22), lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 4) {
                Text("ArrayVision")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text("3D visualization for loudspeaker array projects")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Created by Firsov Aleksandr")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - Updates

    private var updatesCard: some View {
        infoCard(title: "Updates",
                 icon: "arrow.triangle.2.circlepath",
                 tint: Theme.accent) {
            VStack(alignment: .leading, spacing: 12) {
                updateStatus

                Button {
                    Task { await updateChecker.checkForUpdates() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Check for updates")
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Theme.accent.opacity(0.10), in: Capsule())
                    .overlay(Capsule().stroke(Theme.accent.opacity(0.25), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(updateChecker.status == .checking)
                .opacity(updateChecker.status == .checking ? 0.5 : 1)
            }
        }
    }

    @ViewBuilder
    private var updateStatus: some View {
        switch updateChecker.status {
        case .idle, .failed:
            Text("Check GitHub for the latest release.")
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)

        case .checking:
            HStack(spacing: 9) {
                ProgressView()
                    .controlSize(.small)
                    .tint(Theme.accent)
                Text("Checking for updates…")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
            }

        case .upToDate:
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.success)
                Text("You're up to date")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
            }

        case .updateAvailable(let latestVersion):
            updateAvailableBanner(latestVersion)
        }
    }

    private func updateAvailableBanner(_ latestVersion: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Version \(latestVersion) is available")
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text("A newer release is available on GitHub.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 0)
            }

            Button {
                openURL(UpdateChecker.releasesPage)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "safari")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Open releases")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(Theme.accentText)
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(Theme.accent, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.accent.opacity(0.25), lineWidth: 1)
        )
    }

    // MARK: - Building blocks

    private func infoCard<Content: View>(title: String,
                                         icon: String,
                                         tint: Color,
                                         @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(padding: 15)
    }

    private func toolRow(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Theme.textTertiary)
                .frame(width: 16)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(1.5)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}
