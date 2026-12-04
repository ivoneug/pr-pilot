// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

final class AppUpdateService {

    // MARK: - Properties
    private let repository: String
    private let teamID: String
    private let session: URLSession

    // MARK: - Init/Deinit
    init(repository: String, teamID: String, session: URLSession? = nil) {
        self.repository = repository
        self.teamID = teamID
        self.session = session ?? URLSession(
            configuration: .ephemeral,
            delegate: GitHubUpdateRedirectDelegate(),
            delegateQueue: nil
        )
    }

}

// MARK: - AppUpdateServiceProtocol
extension AppUpdateService: AppUpdateServiceProtocol {

    func check(installed: AppVersion) async throws -> AppUpdateAvailability {
        guard !repository.isEmpty, let endpoint = URL(string: "https://api.github.com/repos/\(repository)/releases/latest") else {
            throw AppUpdateError.invalidRelease
        }
        var request = URLRequest(url: endpoint)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue(CommonConstants.appName, forHTTPHeaderField: "User-Agent")

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            try Task.checkCancellation()
            throw AppUpdateError.releaseUnavailable
        }
        guard let http = response as? HTTPURLResponse else {
            throw AppUpdateError.releaseUnavailable
        }
        switch http.statusCode {
        case 404:
            return .noRelease
        case 200:
            guard let release = try? JSONDecoder().decode(GitHubReleaseDTO.self, from: data) else {
                throw AppUpdateError.invalidRelease
            }
            return try release.convertToPlain(installed: installed, repository: repository)
        default:
            throw AppUpdateError.releaseUnavailable
        }
    }

    func download(_ update: AppUpdate) async throws -> URL {
        let (downloaded, response): (URL, URLResponse)
        do {
            (downloaded, response) = try await session.download(from: update.packageURL)
        } catch {
            try Task.checkCancellation()
            throw AppUpdateError.downloadFailed
        }
        let files = FileManager.default
        defer { try? files.removeItem(at: downloaded) }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw AppUpdateError.downloadFailed
        }

        let directory = files.temporaryDirectory
            .appendingPathComponent("PRPilot-\(UUID().uuidString)", isDirectory: true)
        let package = directory.appendingPathComponent("PRPilot.pkg")
        do {
            try files.createDirectory(at: directory, withIntermediateDirectories: false)
            try files.moveItem(at: downloaded, to: package)
            guard let bundleID = Bundle.main.bundleIdentifier else {
                throw AppUpdateError.invalidPackage
            }
            try AppUpdatePackageVerifier.verify(package, update: update, teamID: teamID, bundleID: bundleID)
            try Task.checkCancellation()
            return package
        } catch {
            try? files.removeItem(at: directory)
            try Task.checkCancellation()
            throw error as? AppUpdateError ?? .downloadFailed
        }
    }

}

private final class GitHubUpdateRedirectDelegate: NSObject, URLSessionTaskDelegate {

    private static let allowedHosts: Set<String> = [
        "api.github.com",
        "github.com",
        "release-assets.githubusercontent.com",
        "objects.githubusercontent.com"
    ]

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let url = request.url,
              url.scheme == "https",
              let host = url.host(percentEncoded: false),
              Self.allowedHosts.contains(host) else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }

}
