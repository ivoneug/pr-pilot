// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import AppKit

@MainActor
final class AppUpdateInstaller: AppUpdateInstallerProtocol {

    func open(_ package: URL) async throws {
        guard let installer = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.installer") else {
            throw AppUpdateError.installerUnavailable
        }

        do {
            let configuration = NSWorkspace.OpenConfiguration()
            _ = try await NSWorkspace.shared.open([package], withApplicationAt: installer, configuration: configuration)
        } catch {
            throw AppUpdateError.installerUnavailable
        }

        NSApp.terminate(nil)
    }

}
