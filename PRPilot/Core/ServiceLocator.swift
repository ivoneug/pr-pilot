// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

@MainActor
enum ServiceLocator: ServiceLocatorProtocol {

    // MARK: - Properties
    private static let locator: Resolver = makeLocator()

    // MARK: - Internal methods
    static func resolve<Service>(_ type: Service.Type) -> Service {
        locator.resolve(type)
    }

    // MARK: - Private methods
    private static func makeLocator() -> Resolver {
        ServiceResolver()
            .register(GitHubServiceProtocol.self) { _ in GitHubService() }
            .register(KeychainServiceProtocol.self) { _ in KeychainService() }
            .register(LoginItemServiceProtocol.self) { _ in LoginItemService() }
            .register(UserNotificationsServiceProtocol.self) { _ in UserNotificationsService() }
            .register(TimerSchedulerProtocol.self) { _ in TimerScheduler() }
    }

}
