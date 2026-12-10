import SwiftUI
import UniformTypeIdentifiers

struct ProjectListView: View {
    @EnvironmentObject private var store: ProjectStore
    @AppStorage("appearance") private var appearance = AppThemeMode.light.rawValue
    @State private var showImporter = false
    @State private var showAbout = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    hero
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 10, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }

                if store.projects.isEmpty {
                    Section {
                        emptyState
                            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 20, trailing: 16))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                } else {
                    Section {
                        ForEach(store.projects) { project in
                            NavigationLink {
                                ProjectDetailView(project: project)
                            } label: {
                                ProjectRow(project: project)
                            }
                            .buttonStyle(.plain)
                            .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    store.delete(project)
                                } label: {
                                    Label("Удалить", systemImage: "trash")
                                }
                            }
                            .contextMenu {
                                Button(role: .destructive) {
                                    store.delete(project)
                                } label: {
                                    Label("Удалить проект", systemImage: "trash")
                                }
                            }
                        }
                    } header: {
                        Text("Проекты")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("ArrayVision")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showImporter = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .bold))
                            .frame(width: 32, height: 32)
                            .background(Theme.accent.opacity(0.14), in: Circle())
                    }
                    .accessibilityLabel("Импортировать проект")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showAbout = true
                    } label: {
                        Image(systemName: "info.circle")
                    }
                    .accessibilityLabel("О приложении")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        ForEach(AppThemeMode.allCases) { mode in
                            Button {
                                appearance = mode.rawValue
                            } label: {
                                Label(mode.title,
                                      systemImage: appearance == mode.rawValue ? "checkmark" : mode.icon)
                            }
                        }
                    } label: {
                        Image(systemName: currentTheme.icon)
                    }
                    .accessibilityLabel("Тема оформления")
                }
            }
        }
        .tint(Theme.accent)
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: allowedTypes,
                      allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                importFile(url)
            case .failure(let error):
                errorMessage = error.localizedDescription
            }
        }
        .sheet(isPresented: $showAbout) {
            AboutView()
        }
        .alert("Не удалось импортировать проект",
               isPresented: Binding(get: { errorMessage != nil },
                                    set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .overlay {
            if store.isImporting {
                ZStack {
                    Theme.scrim.ignoresSafeArea()
                    VStack(spacing: 14) {
                        ProgressView()
                            .tint(Theme.accent)
                            .scaleEffect(1.15)
                        Text("Читаю проект…")
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 22)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
            }
        }
        .task {
            await store.importInboxIfNeeded()
            if let error = store.lastError {
                errorMessage = error
                store.lastError = nil
            }
        }
        .onOpenURL { url in
            importFile(url)
        }
    }

    private var allowedTypes: [UTType] {
        var types: [UTType] = [.data]
        for ext in ["xmlp", "xmls", "dbpr"] {
            if let type = UTType(filenameExtension: ext) {
                types.append(type)
            }
        }
        return types
    }

    private var currentTheme: AppThemeMode {
        AppThemeMode(rawValue: appearance) ?? .light
    }

    private func importFile(_ url: URL) {
        Task {
            do {
                _ = try await store.importProject(at: url)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Hero

    private var hero: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(
                            LinearGradient(colors: [Theme.accent.opacity(0.26), Theme.accent.opacity(0.05)],
                                           startPoint: .topLeading,
                                           endPoint: .bottomTrailing)
                        )
                    Image(systemName: "hifispeaker.2.fill")
                        .font(.system(size: 25, weight: .regular))
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 52, height: 52)
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke(Theme.accent.opacity(0.22), lineWidth: 1)
                )

                VStack(alignment: .leading, spacing: 5) {
                    Text("3D-проекты акустики")
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text("Soundvision .xmlp и ArrayCalc .dbpr")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                metric(value: "\(store.projects.count)", label: "проектов")
                metric(value: "\(store.projects.reduce(0) { $0 + $1.speakerCount })", label: "громкоговорителей")
                metric(value: "\(store.projects.reduce(0) { $0 + $1.venue.count })", label: "объектов зала")
            }

            Button {
                showImporter = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 14, weight: .semibold))
                    Text("Импортировать проект")
                        .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(Theme.accentText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    LinearGradient(colors: [Theme.accent, Theme.accentSecondary],
                                   startPoint: .topLeading,
                                   endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                )
            }
            .buttonStyle(.plain)
        }
        .padding(17)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(colors: [Theme.heroTop, Theme.heroBottom],
                                   startPoint: .topLeading,
                                   endPoint: .bottomTrailing)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(
                    LinearGradient(colors: [Theme.accent.opacity(0.28), Theme.stroke],
                                   startPoint: .topLeading,
                                   endPoint: .bottomTrailing),
                    lineWidth: 1
                )
        )
    }

    private func metric(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(Theme.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(Theme.fillSubtle, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Theme.accent.opacity(0.07))
                    .frame(width: 104, height: 104)
                Circle()
                    .stroke(Theme.accent.opacity(0.18), lineWidth: 1)
                    .frame(width: 78, height: 78)
                Image(systemName: "cube.transparent")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(Theme.accent.opacity(0.9))
            }

            VStack(spacing: 7) {
                Text("Пока нет проектов")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text("Откройте проект Soundvision или ArrayCalc — зал, массивы и координаты появятся здесь.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
            }

            HStack(spacing: 7) {
                tag("xmlp")
                tag("xmls")
                tag("dbpr")
            }

            Button {
                showImporter = true
            } label: {
                Label("Выбрать файл", systemImage: "folder")
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Theme.accent.opacity(0.10), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .padding(.horizontal, 22)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
    }

    private func tag(_ text: String) -> some View {
        Text(".\(text)")
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Theme.fill, in: Capsule())
    }
}

// MARK: - Project row

struct ProjectRow: View {
    let project: ProjectDocument

    var body: some View {
        HStack(spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(colors: [tint.opacity(0.22), tint.opacity(0.05)],
                                       startPoint: .topLeading,
                                       endPoint: .bottomTrailing)
                    )
                Image(systemName: project.format.icon)
                    .font(.system(size: 20, weight: .light))
                    .foregroundStyle(tint)
            }
            .frame(width: 48, height: 48)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(tint.opacity(0.20), lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 6) {
                Text(project.name)
                    .font(.system(size: 15.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 7) {
                    FormatBadge(format: project.format, compact: true)
                    Text(Format.date(project.modifiedAt ?? project.importedAt))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Theme.textTertiary)
                }

                HStack(spacing: 12) {
                    Label("\(project.rigCount)", systemImage: "square.stack.3d.up")
                    Label("\(project.speakerCount)", systemImage: "hifispeaker")
                    Label("\(project.venue.count)", systemImage: "building.columns")
                }
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .labelStyle(CompactLabelStyle())
            }

            Spacer(minLength: 2)
        }
        .padding(13)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
        .contentShape(Rectangle())
    }

    private var tint: Color {
        project.format == .soundvision ? Theme.accent : Theme.accentWarm
    }
}

struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
                .font(.system(size: 9))
            configuration.title
        }
    }
}
