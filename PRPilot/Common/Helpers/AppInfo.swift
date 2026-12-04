// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

enum AppInfo {

    static var version: AppVersion? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else {
            return nil
        }
        return AppVersion(value)
    }

    static var releaseRepository: String {
        Bundle.main.object(forInfoDictionaryKey: "PRPilotReleaseRepository") as? String ?? ""
    }

    static var updateTeamID: String {
        Bundle.main.object(forInfoDictionaryKey: "PRPilotUpdateTeamID") as? String ?? ""
    }

    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

}
