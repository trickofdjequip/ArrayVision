import Foundation
import Combine

/// Performs a single, user-visible check against the public GitHub releases API.
/// No background polling, no analytics.
@MainActor
final class UpdateChecker: ObservableObject {
    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case updateAvailable(String)
        case failed
    }

    static let releasesPage = URL(string: "https://github.com/trickofdjequip/ArrayVision/releases")!

    private static let latestReleaseEndpoint = URL(string: "https://api.github.com/repos/trickofdjequip/ArrayVision/releases/latest")!

    @Published private(set) var status: Status = .idle

    private var isRequestInFlight = false

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    func checkForUpdates() async {
        guard !isRequestInFlight else { return }
        isRequestInFlight = true
        status = .checking
        defer { isRequestInFlight = false }

        do {
            let latest = try await fetchLatestVersion()
            if VersionNumber(latest) > VersionNumber(currentVersion) {
                status = .updateAvailable(latest)
            } else {
                status = .upToDate
            }
        } catch {
            // Offline, rate-limited or no published release: stay quiet.
            status = .failed
        }
    }

    private func fetchLatestVersion() async throws -> String {
        var request = URLRequest(url: Self.latestReleaseEndpoint)
        request.timeoutInterval = 8
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("ArrayVision", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw UpdateError.badResponse
        }

        let release = try JSONDecoder().decode(Release.self, from: data)
        let version = Self.normalized(release.tagName)
        guard !version.isEmpty else { throw UpdateError.missingTag }
        return version
    }

    private static func normalized(_ tagName: String) -> String {
        var value = tagName.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.first == "v" || value.first == "V" {
            value.removeFirst()
        }
        return value
    }

    private struct Release: Decodable {
        let tagName: String

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
        }
    }

    private enum UpdateError: Error {
        case badResponse
        case missingTag
    }
}

/// Numeric semantic version comparison: 1.10 is newer than 1.9.
/// Missing components count as zero, so 1.2 == 1.2.0.
struct VersionNumber: Comparable {
    private let components: [Int]

    init(_ string: String) {
        var value = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.first == "v" || value.first == "V" {
            value.removeFirst()
        }

        let core = value.split(whereSeparator: { $0 == "-" || $0 == "+" })
            .first.map(String.init) ?? ""

        components = core.split(separator: ".").map { component in
            let digits = component.prefix(while: { $0.isNumber })
            return Int(digits) ?? 0
        }
    }

    static func < (lhs: VersionNumber, rhs: VersionNumber) -> Bool {
        let count = max(lhs.components.count, rhs.components.count)
        for index in 0..<count {
            let left = index < lhs.components.count ? lhs.components[index] : 0
            let right = index < rhs.components.count ? rhs.components[index] : 0
            if left != right {
                return left < right
            }
        }
        return false
    }

    static func == (lhs: VersionNumber, rhs: VersionNumber) -> Bool {
        let count = max(lhs.components.count, rhs.components.count)
        for index in 0..<count {
            let left = index < lhs.components.count ? lhs.components[index] : 0
            let right = index < rhs.components.count ? rhs.components[index] : 0
            if left != right {
                return false
            }
        }
        return true
    }
}
