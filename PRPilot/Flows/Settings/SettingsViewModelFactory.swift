// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Combine

enum SettingsViewModelFactory {

    @MainActor
    static func build(with navigation: CurrentValueSubject<RootCoordinator.NavigationEvent?, Never>) -> SettingsViewModel {
        @Dependency
        var provider: PullRequestsProviderProtocol
        @Dependency
        var loginItemService: LoginItemServiceProtocol
        @Dependency
        var userNotificationsService: UserNotificationsServiceProtocol
        @Dependency
        var updatesProvider: AppUpdatesProviderProtocol

        return SettingsViewModel(
            provider: provider,
            loginItemService: loginItemService,
            userNotificationsService: userNotificationsService,
            updatesProvider: updatesProvider,
            navigation: navigation
        )
    }

}
