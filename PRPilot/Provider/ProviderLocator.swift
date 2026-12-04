// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

@MainActor
enum ProviderLocator: ServiceLocatorProtocol {

    // MARK: - Properties
    private static let locator: Resolver = makeLocator()

    // MARK: - Internal methods
    static func resolve<Service>(_ type: Service.Type) -> Service {
        locator.resolve(type)
    }

    // MARK: - Private methods
    private static func makeLocator() -> Resolver {
        ServiceResolver()
            .register(LoginItemServiceProtocol.self) { _ in
                ServiceLocator.resolve(LoginItemServiceProtocol.self)
            }
            .register(UserNotificationsServiceProtocol.self) { _ in
                ServiceLocator.resolve(UserNotificationsServiceProtocol.self)
            }
            .register(AppUpdatesProviderProtocol.self) { _ in
                AppUpdatesProvider(
                    installedVersion: AppInfo.version,
                    updateService: ServiceLocator.resolve(AppUpdateServiceProtocol.self),
                    installer: ServiceLocator.resolve(AppUpdateInstallerProtocol.self),
                    timerScheduler: ServiceLocator.resolve(TimerSchedulerProtocol.self)
                )
            }
            .register(PullRequestsProviderProtocol.self) { resolver in
                PullRequestsProvider(
                    gitHubService: ServiceLocator.resolve(GitHubServiceProtocol.self),
                    keychainService: ServiceLocator.resolve(KeychainServiceProtocol.self),
                    timerScheduler: ServiceLocator.resolve(TimerSchedulerProtocol.self),
                    userNotificationsService: resolver.resolve(UserNotificationsServiceProtocol.self)
                )
            }
    }

}
