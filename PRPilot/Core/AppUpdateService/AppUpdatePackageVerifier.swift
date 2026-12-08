// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import CryptoKit
import Foundation

enum AppUpdatePackageVerifier {

    // MARK: - Internal methods
    static func verify(_ url: URL, update: AppUpdate, teamID: String, bundleID: String) throws {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }

        var hash = SHA256()
        var bytes: Int64 = 0
        while let chunk = try file.read(upToCount: Constants.chunkSize), !chunk.isEmpty {
            try Task.checkCancellation()
            bytes += Int64(chunk.count)
            guard bytes <= update.packageSize else {
                throw AppUpdateError.invalidPackage
            }
            hash.update(data: chunk)
        }
        let digest = hash.finalize().map { String(format: "%02x", $0) }.joined()
        guard bytes == update.packageSize, digest == update.sha256 else {
            throw AppUpdateError.invalidPackage
        }

        try Task.checkCancellation()
        guard let signature = try runPackageUtility(["--check-signature", url.path]),
              isTrustedSignature(signature, teamID: teamID) else {
            throw AppUpdateError.invalidPackage
        }

        try Task.checkCancellation()
        let expanded = url.deletingLastPathComponent().appendingPathComponent("Metadata", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: expanded) }
        guard try runPackageUtility(["--expand", url.path, expanded.path]) != nil else {
            throw AppUpdateError.invalidPackage
        }
        let distribution = expanded.appendingPathComponent("Distribution")
        guard let data = try? Data(contentsOf: distribution),
              matchesProduct(data, bundleID: bundleID, version: update.version) else {
            throw AppUpdateError.invalidPackage
        }
    }

    static func matchesProduct(_ data: Data, bundleID: String, version: AppVersion) -> Bool {
        guard let document = try? XMLDocument(data: data, options: .nodeLoadExternalEntitiesNever),
              let root = document.rootElement(),
              root.name == "installer-gui-script" else {
            return false
        }
        let products = root.elements(forName: "product")
        guard products.count == 1, let product = products.first else {
            return false
        }
        return product.attribute(forName: "id")?.stringValue == bundleID &&
            product.attribute(forName: "version")?.stringValue == version.description
    }

    static func isTrustedSignature(_ output: String, teamID: String) -> Bool {
        guard !teamID.isEmpty else {
            return false
        }
        let lines = output.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        // pkgutil omits the notarization line inside the App Sandbox, so require the distribution
        // status here and leave the notarization check to Gatekeeper when Installer opens the package.
        guard lines.contains(Constants.distributionStatus),
              let leaf = lines.first(where: { $0.hasPrefix("1. ") }) else {
            return false
        }
        return leaf.hasPrefix("1. Developer ID Installer: ") && leaf.hasSuffix(" (\(teamID))")
    }

    // MARK: - Private methods
    private static func runPackageUtility(_ arguments: [String]) throws -> String? {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: Constants.packageUtility)
        process.arguments = arguments
        process.environment = ["LC_ALL": "C"]
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            return nil
        }
        return String(decoding: data, as: UTF8.self)
    }

}

private enum Constants {
    static let packageUtility = "/usr/sbin/pkgutil"
    static let chunkSize = 64 * 1024
    static let distributionStatus = "Status: signed by a developer certificate issued by Apple for distribution"
}
