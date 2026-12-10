import Foundation
import Combine

@MainActor
final class ProjectStore: ObservableObject {
    @Published private(set) var projects: [ProjectDocument] = []
    @Published var isImporting = false
    @Published var lastError: String?

    private var didScanInbox = false

    private var storageDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask)[0]
        let directory = base.appendingPathComponent("ArrayVision", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory,
                                                 withIntermediateDirectories: true)
        return directory
    }

    private var projectsURL: URL {
        storageDirectory.appendingPathComponent("projects.json")
    }

    init() {
        load()
    }

    // MARK: - Import

    @discardableResult
    func importProject(at url: URL) async throws -> ProjectDocument {
        isImporting = true
        defer { isImporting = false }

        let fileName = url.lastPathComponent
        let ext = url.pathExtension.lowercased()
        let modifiedAt = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate]) as? Date

        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        let data: Data
        do {
            data = try Data(contentsOf: url, options: .mappedIfSafe)
        } catch {
            throw ParserError.fileRead(error.localizedDescription)
        }

        let project: ProjectDocument
        switch ext {
        case "xmlp", "xmls":
            project = try await Task.detached(priority: .userInitiated) {
                try SoundvisionParser.parse(data: data, fileName: fileName, modifiedAt: modifiedAt)
            }.value

        case "dbpr":
            project = try await Task.detached(priority: .userInitiated) {
                let temp = FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString)
                    .appendingPathExtension("dbpr")
                defer { try? FileManager.default.removeItem(at: temp) }
                do {
                    try data.write(to: temp, options: .atomic)
                } catch {
                    throw ParserError.fileRead(error.localizedDescription)
                }
                return try ArrayCalcParser.parse(fileURL: temp, fileName: fileName)
            }.value

        default:
            throw ParserError.unsupportedFormat(ext.isEmpty ? "unknown" : ext)
        }

        projects.removeAll { $0.id == project.id }
        projects.insert(project, at: 0)
        save()

        if url.path.contains("/Documents/Inbox/") {
            try? FileManager.default.removeItem(at: url)
        }
        return project
    }

    func delete(_ project: ProjectDocument) {
        projects.removeAll { $0.id == project.id }
        save()
    }

    // MARK: - Files opened from other apps / dropped into Documents

    func importInboxIfNeeded() async {
        guard !didScanInbox else { return }
        didScanInbox = true

        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let inbox = documents.appendingPathComponent("Inbox", isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(at: inbox,
                                                                       includingPropertiesForKeys: nil) else {
            return
        }

        let supported = Set(["xmlp", "xmls", "dbpr"])
        for file in files where supported.contains(file.pathExtension.lowercased()) {
            do {
                _ = try await importProject(at: file)
                try? FileManager.default.removeItem(at: file)
            } catch {
                lastError = error.localizedDescription
            }
        }
    }

    // MARK: - Persistence

    private func load() {
        guard let data = try? Data(contentsOf: projectsURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            projects = try decoder.decode([ProjectDocument].self, from: data)
            projects.sort { $0.importedAt > $1.importedAt }
        } catch {
            // Keep the broken file for diagnostics and start clean.
            let backup = storageDirectory.appendingPathComponent("projects-broken.json")
            try? data.write(to: backup)
            try? FileManager.default.removeItem(at: projectsURL)
            projects = []
        }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        do {
            let data = try encoder.encode(projects)
            try data.write(to: projectsURL, options: .atomic)
        } catch {
            lastError = "Не удалось сохранить проекты: \(error.localizedDescription)"
        }
    }
}
