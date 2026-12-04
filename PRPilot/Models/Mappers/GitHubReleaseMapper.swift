// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

extension GitHubReleaseDTO {

    func convertToPlain(installed: AppVersion, repository: String) throws -> AppUpdateAvailability {
        guard !draft, !prerelease else {
            return .noRelease
        }
        guard let version = AppVersion(tag) else {
            throw AppUpdateError.invalidRelease
        }
        guard version > installed else {
            return .upToDate
        }
        guard let asset = assets.first(where: { $0.name == "PRPilot.pkg" && $0.state == "uploaded" }) else {
            return .missingPackage(version)
        }
        let downloadURL = URL(string: "https://github.com/\(repository)/releases/download/\(tag)/PRPilot.pkg")
        guard asset.downloadURL == downloadURL,
              asset.size > .zero,
              let digest = asset.digest,
              digest.hasPrefix("sha256:") else {
            throw AppUpdateError.invalidRelease
        }
        let sha256 = digest.dropFirst("sha256:".count).lowercased()
        guard sha256.utf8.count == 64, sha256.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else {
            throw AppUpdateError.invalidRelease
        }
        return .available(AppUpdate(version: version, packageURL: asset.downloadURL, packageSize: asset.size, sha256: sha256))
    }

}
