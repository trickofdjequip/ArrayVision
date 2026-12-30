import SwiftUI
import UniformTypeIdentifiers

struct RigFocus: Equatable {
    var token = UUID()
    var rigID: String
}

enum DetailTab: String, CaseIterable, Identifiable {
    case scene
    case speakers
    case venue

    var id: String { rawValue }

    var title: String {
        switch self {
        case .scene: return "3D"
        case .speakers: return "Sources"
        case .venue: return "Venue"
        }
    }

    var icon: String {
        switch self {
        case .scene: return "cube.transparent"
        case .speakers: return "square.stack.3d.up"
        case .venue: return "building.columns"
        }
    }
}

struct ProjectDetailView: View {
    let project: ProjectDocument

    @State private var selectedTab: DetailTab = .scene
    @State private var selectedRigID: String?
    @State private var dataRequest: RigFocus?
    @State private var focus: RigFocus?
    @State private var isExporting = false
    @State private var exportError: String?

    var body: some View {
        VStack(spacing: 0) {
            metadataBar
            if project.needsReimport == true {
                reimportBanner
            }
            tabBar
            tabContent
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(project.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isExporting = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Export CSV")
            }
        }
        .fileExporter(isPresented: $isExporting,
                      document: CSVFile(text: project.csvRepresentation()),
                      contentType: .commaSeparatedText,
                      defaultFilename: safeFileName(project.name)) { result in
            if case .failure(let error) = result {
                exportError = error.localizedDescription
            }
        }
        .alert("Couldn't export",
               isPresented: Binding(get: { exportError != nil },
                                    set: { if !$0 { exportError = nil } })) {
            Button("OK", role: .cancel) { exportError = nil }
        } message: {
            Text(exportError ?? "")
        }
    }

    // MARK: - Chrome

    private var metadataBar: some View {
        HStack(spacing: 8) {
            FormatBadge(format: project.format)
            Spacer(minLength: 0)
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(Theme.textSecondary)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private var reimportBanner: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.danger)
            Text("This project was parsed by an older version. Re-import the original file to apply the latest geometry fixes.")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(1.5)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Theme.danger.opacity(0.10),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var tabBar: some View {
        HStack(spacing: 3) {
            ForEach(DetailTab.allCases) { tab in
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(tab.title)
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(selectedTab == tab ? Theme.accentText : Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        if selectedTab == tab {
                            Capsule()
                                .fill(Theme.accent)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Theme.card, in: Capsule())
        .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .scene:
            Scene3DTab(project: project,
                       selectedRigID: $selectedRigID,
                       focus: $focus,
                       onShowData: { rig in
                           selectedRigID = rig.id
                           dataRequest = RigFocus(rigID: rig.id)
                           withAnimation(.easeInOut(duration: 0.18)) {
                               selectedTab = .speakers
                           }
                       })
        case .speakers:
            SpeakerListView(project: project,
                            selectedRigID: $selectedRigID,
                            dataRequest: $dataRequest,
                            onShowIn3D: { rig in
                                selectedRigID = rig.id
                                focus = RigFocus(rigID: rig.id)
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    selectedTab = .scene
                                }
                            })
        case .venue:
            VenueListView(project: project)
        }
    }
}

// MARK: - CSV document

struct CSVFile: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }

    var text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        if let data = configuration.file.regularFileContents,
           let string = String(data: data, encoding: .utf8) {
            text = string
        } else {
            text = ""
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
