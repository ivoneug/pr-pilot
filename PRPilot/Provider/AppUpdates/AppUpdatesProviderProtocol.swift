// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Combine

struct AppUpdatesState: Equatable {

    enum Activity: Equatable {
        case idle
        case checking
        case downloading
    }

    var activity = Activity.idle
    var availability: AppUpdateAvailability?
    var error: AppUpdateError?

}

@MainActor
protocol AppUpdatesProviderProtocol: AnyObject {

    var installedVersion: AppVersion? { get }
    var state: AppUpdatesState { get }
    var publisher: AnyPublisher<Void, Never> { get }

    func start()
    func stop()
    func checkForUpdates()
    func installUpdate()

}
