// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

enum AppInfo {

    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

}
