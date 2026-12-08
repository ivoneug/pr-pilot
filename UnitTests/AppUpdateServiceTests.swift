// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

@testable import PRPilot

import CryptoKit
import Foundation
import XCTest

final class AppUpdateServiceTests: XCTestCase {

    func testComparesVersionsNumerically() throws {
        let older = try XCTUnwrap(AppVersion("v1.9.9"))
        let newer = try XCTUnwrap(AppVersion("1.10.0"))
        XCTAssertLessThan(older, newer)
        XCTAssertNil(AppVersion("v1.10.0-rc.1"))
        XCTAssertNil(AppVersion("1.10.0/PRPilot.pkg"))
    }

    func testSupportsNewerStableReleasesWithTheExpectedPackage() throws {
        let installed = try XCTUnwrap(AppVersion("1.9.9"))
        let release = try decodeRelease()
        let availability = try release.convertToPlain(installed: installed, repository: "ivoneug/pr-pilot")
        guard case .available(let update) = availability else {
            return XCTFail("Expected an update")
        }
        XCTAssertEqual(update.version.description, "1.10.0")
        XCTAssertEqual(update.packageSize, 123)
        XCTAssertEqual(update.sha256, String(repeating: "a", count: 64))
        XCTAssertEqual(try release.convertToPlain(installed: update.version, repository: "ivoneug/pr-pilot"), .upToDate)
    }

    func testSkipsDraftsAndPrereleasesAndReportsMissingPackage() throws {
        let installed = try XCTUnwrap(AppVersion("1.9.9"))
        for release in [try decodeRelease(draft: true), try decodeRelease(prerelease: true)] {
            XCTAssertEqual(try release.convertToPlain(installed: installed, repository: "ivoneug/pr-pilot"), .noRelease)
        }
        let missing = try decodeRelease(hasPackage: false)
        XCTAssertEqual(
            try missing.convertToPlain(installed: installed, repository: "ivoneug/pr-pilot"),
            .missingPackage(try XCTUnwrap(AppVersion("1.10.0")))
        )
    }

    func testRejectsUnexpectedDownloadURLAndMissingDigest() throws {
        let installed = try XCTUnwrap(AppVersion("1.9.9"))
        let foreign = try decodeRelease(downloadURL: "https://example.com/PRPilot.pkg")
        let unchecked = try decodeRelease(digest: "")
        for release in [foreign, unchecked] {
            XCTAssertThrowsError(try release.convertToPlain(installed: installed, repository: "ivoneug/pr-pilot")) {
                XCTAssertEqual($0 as? AppUpdateError, .invalidRelease)
            }
        }
    }

    func testOnlyTrustsDeveloperIDInstallerFromTheExpectedTeam() {
        let signature = """
        Status: signed by a developer certificate issued by Apple for distribution
        Notarization: trusted by the Apple notary service
        Certificate Chain:
        1. Developer ID Installer: PR Pilot (TESTTEAM01)
        2. Developer ID Certification Authority
        """
        XCTAssertTrue(AppUpdatePackageVerifier.isTrustedSignature(signature, teamID: "TESTTEAM01"))
        XCTAssertFalse(AppUpdatePackageVerifier.isTrustedSignature(signature, teamID: "TESTTEAM02"))
        XCTAssertFalse(AppUpdatePackageVerifier.isTrustedSignature(signature, teamID: ""))
        let development = signature.replacingOccurrences(of: "for distribution", with: "for development")
        XCTAssertFalse(AppUpdatePackageVerifier.isTrustedSignature(development, teamID: "TESTTEAM01"))
        let application = signature.replacingOccurrences(of: "Developer ID Installer", with: "Developer ID Application")
        XCTAssertFalse(AppUpdatePackageVerifier.isTrustedSignature(application, teamID: "TESTTEAM01"))
    }

    func testTrustsSandboxedSignatureOutputWithoutNotarizationLine() {
        // pkgutil prints no notarization line when it runs inside the App Sandbox.
        let signature = """
        Status: signed by a developer certificate issued by Apple for distribution
        Signed with a trusted timestamp on: 2026-12-08 09:43:51 +0000
        Certificate Chain:
         1. Developer ID Installer: PR Pilot (TESTTEAM01)
            Expires: 2028-01-03 16:02:09 +0000
         2. Developer ID Certification Authority
        """
        XCTAssertTrue(AppUpdatePackageVerifier.isTrustedSignature(signature, teamID: "TESTTEAM01"))
    }

    func testRejectsWrongSignedPackageProductVersion() throws {
        let distribution = Data(#"""
        <installer-gui-script minSpecVersion="2">
          <product id="dev.ivon.PRPilot" version="1.10.0"/>
        </installer-gui-script>
        """#.utf8)
        let version = try XCTUnwrap(AppVersion("1.10.0"))
        let older = try XCTUnwrap(AppVersion("1.9.9"))
        XCTAssertTrue(AppUpdatePackageVerifier.matchesProduct(distribution, bundleID: "dev.ivon.PRPilot", version: version))
        XCTAssertFalse(AppUpdatePackageVerifier.matchesProduct(distribution, bundleID: "dev.ivon.PRPilot", version: older))
        XCTAssertFalse(AppUpdatePackageVerifier.matchesProduct(distribution, bundleID: "dev.ivon.XcodePilot", version: version))
    }

    func testRejectsCorruptAndUnsignedInstallers() throws {
        let bytes = Data("unsigned package fixture".utf8)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try bytes.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let version = try XCTUnwrap(AppVersion("1.10.0"))
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        for sha256 in [String(repeating: "a", count: 64), digest] {
            let update = AppUpdate(version: version, packageURL: url, packageSize: Int64(bytes.count), sha256: sha256)
            XCTAssertThrowsError(
                try AppUpdatePackageVerifier.verify(url, update: update, teamID: "TESTTEAM01", bundleID: "dev.ivon.PRPilot")
            ) { error in
                XCTAssertEqual(error as? AppUpdateError, .invalidPackage)
            }
        }
    }

    private func decodeRelease(
        draft: Bool = false,
        prerelease: Bool = false,
        hasPackage: Bool = true,
        downloadURL: String = "https://github.com/ivoneug/pr-pilot/releases/download/v1.10.0/PRPilot.pkg",
        digest: String = "sha256:" + String(repeating: "a", count: 64)
    ) throws -> GitHubReleaseDTO {
        let asset = """
        {"name":"PRPilot.pkg","state":"uploaded","size":123,"digest":"\(digest)","browser_download_url":"\(downloadURL)"}
        """
        let data = Data("""
        {"tag_name":"v1.10.0","draft":\(draft),"prerelease":\(prerelease),"assets":[\(hasPackage ? asset : "")]}
        """.utf8)
        return try JSONDecoder().decode(GitHubReleaseDTO.self, from: data)
    }

}
