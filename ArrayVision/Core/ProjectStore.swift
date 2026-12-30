import Foundation
import Combine

@MainActor
final class ProjectStore: ObservableObject {
    /// Bump when parsing/geometry rules change so cached projects are rebuilt.
    static let currentDataVersion = 15

    @Published private(set) var projects: [ProjectDocument] = []
    @Published var isImporting = false
    @Published var lastError: String?

    private var didScanInbox = false
    private var isRefreshing = false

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

    private var sourcesDirectory: URL {
        let directory = storageDirectory.appendingPathComponent("Sources", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory,
                                                 withIntermediateDirectories: true)
        return directory
    }

    init() {
        load()
        Task { await refreshOutdatedProjects() }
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

        var project = try await Task.detached(priority: .userInitiated) {
            try Self.parse(data: data, fileName: fileName, ext: ext, modifiedAt: modifiedAt)
        }.value

        // Re-importing the same source replaces the cached document while
        // keeping its identity and original import date.
        if let existing = projects.first(where: {
            $0.sourceFileName == project.sourceFileName && $0.format == project.format
        }) {
            project.id = existing.id
            project.importedAt = existing.importedAt
        }
        project.dataVersion = Self.currentDataVersion
        project.needsReimport = false
        saveSource(data, for: project)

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
        try? FileManager.default.removeItem(at: sourceURL(for: project))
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

    // MARK: - Cache refresh

    /// Rebuilds documents parsed by an older app version when the original
    /// source file has been cached. Projects imported before source caching
    /// existed are flagged so the UI can ask for a one-time re-import.
    private func refreshOutdatedProjects() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        var changed = false
        for old in projects {
            guard (old.dataVersion ?? 0) < Self.currentDataVersion else { continue }
            let source = sourceURL(for: old)

            guard FileManager.default.fileExists(atPath: source.path) else {
                if markNeedsReimport(old.id) { changed = true }
                continue
            }

            do {
                let data = try Data(contentsOf: source)
                let ext = source.pathExtension.lowercased()
                var refreshed = try await Task.detached(priority: .utility) {
                    try Self.parse(data: data,
                                   fileName: old.sourceFileName,
                                   ext: ext,
                                   modifiedAt: old.modifiedAt)
                }.value
                refreshed.id = old.id
                refreshed.importedAt = old.importedAt
                refreshed.dataVersion = Self.currentDataVersion
                refreshed.needsReimport = false
                if let index = projects.firstIndex(where: { $0.id == old.id }) {
                    projects[index] = refreshed
                    changed = true
                }
            } catch {
                if markNeedsReimport(old.id, detail: error.localizedDescription) {
                    changed = true
                }
            }
        }

        if changed { save() }
    }

    @discardableResult
    private func markNeedsReimport(_ id: UUID, detail: String? = nil) -> Bool {
        guard let index = projects.firstIndex(where: { $0.id == id }) else { return false }
        var project = projects[index]
        if project.needsReimport == true { return false }
        project.needsReimport = true
        let message = "This project was parsed by an older version. Re-import the original file to apply the latest geometry fixes."
        if !project.warnings.contains(where: { $0.contains("Re-import the original file") }) {
            project.warnings.append(message)
        }
        if let detail, !detail.isEmpty {
            project.warnings.append(detail)
        }
        projects[index] = project
        return true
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
            lastError = "Couldn't save projects: \(error.localizedDescription)"
        }
    }

    // MARK: - Source cache

    private func saveSource(_ data: Data, for project: ProjectDocument) {
        try? data.write(to: sourceURL(for: project), options: .atomic)
    }

    private func sourceURL(for project: ProjectDocument) -> URL {
        let rawExt = (project.sourceFileName as NSString).pathExtension.lowercased()
        let ext = rawExt.isEmpty
            ? (project.format == .soundvision ? "xmlp" : "dbpr")
            : rawExt
        return sourcesDirectory.appendingPathComponent("\(project.id.uuidString).\(ext)")
    }

    // MARK: - Parsing

    private nonisolated static func parse(data: Data,
                                          fileName: String,
                                          ext: String,
                                          modifiedAt: Date?) throws -> ProjectDocument {
        switch ext {
        case "xmlp", "xmls":
            return try SoundvisionParser.parse(data: data,
                                               fileName: fileName,
                                               modifiedAt: modifiedAt)

        case "dbpr":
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

        default:
            throw ParserError.unsupportedFormat(ext.isEmpty ? "unknown" : ext)
        }
    }
}
