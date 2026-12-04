// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

@testable import PRPilot

import Combine
import Foundation
import XCTest

final class AppUpdatesProviderTests: XCTestCase {

    @MainActor
    func testChecksAtLaunchAndInstallsOnlyAfterExplicitRequest() async throws {
        let installed = try XCTUnwrap(AppVersion("1.2.0"))
        let newer = try XCTUnwrap(AppVersion("1.3.0"))
        let package = URL(fileURLWithPath: "/tmp/PRPilot-test.pkg")
        let update = AppUpdate(version: newer, packageURL: package, packageSize: 1, sha256: "")
        let service = TestUpdateService(update: update)
        let installer = TestUpdateInstaller()
        let provider = AppUpdatesProvider(
            installedVersion: installed,
            updateService: service,
            installer: installer,
            timerScheduler: TimerScheduler()
        )
        defer { provider.stop() }

        let available = expectation(description: "Launch check found an update")
        let availability = provider.publisher
            .filter { provider.state.availability == .available(update) && provider.state.activity == .idle }
            .prefix(1)
            .sink { available.fulfill() }
        provider.start()
        provider.checkForUpdates()
        await fulfillment(of: [available], timeout: 2)
        availability.cancel()

        XCTAssertEqual(service.checks, 1)
        XCTAssertEqual(service.downloads, [])
        XCTAssertNil(installer.openedPackage)

        let installationFinished = expectation(description: "Installer received the downloaded package")
        let installation = provider.publisher
            .filter { installer.openedPackage == package && provider.state.activity == .idle }
            .prefix(1)
            .sink { installationFinished.fulfill() }
        provider.installUpdate()
        provider.installUpdate()
        await fulfillment(of: [installationFinished], timeout: 2)
        installation.cancel()

        XCTAssertEqual(service.downloads, [update])
        XCTAssertEqual(installer.openedPackage, package)
    }

}

@MainActor
private final class TestUpdateService: AppUpdateServiceProtocol {

    private let update: AppUpdate
    private(set) var checks = 0
    private(set) var downloads: [AppUpdate] = []

    init(update: AppUpdate) {
        self.update = update
    }

    func check(installed: AppVersion) async throws -> AppUpdateAvailability {
        checks += 1
        return .available(update)
    }

    func download(_ update: AppUpdate) async throws -> URL {
        downloads.append(update)
        return update.packageURL
    }

}

@MainActor
private final class TestUpdateInstaller: AppUpdateInstallerProtocol {

    private(set) var openedPackage: URL?

    func open(_ package: URL) async throws {
        openedPackage = package
    }

}
