// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

protocol AppUpdateServiceProtocol: AnyObject {

    func check(installed: AppVersion) async throws -> AppUpdateAvailability
    func download(_ update: AppUpdate) async throws -> URL

}

@MainActor
protocol AppUpdateInstallerProtocol: AnyObject {

    func open(_ package: URL) async throws

}
