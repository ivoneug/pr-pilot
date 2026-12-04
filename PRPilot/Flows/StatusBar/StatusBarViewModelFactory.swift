// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

enum StatusBarViewModelFactory {

    @MainActor
    static func build() -> StatusBarViewModel {
        @Dependency
        var provider: PullRequestsProviderProtocol
        @Dependency
        var updatesProvider: AppUpdatesProviderProtocol
        @RepositoryDependency
        var appStateRepository: AppStateRepository

        return StatusBarViewModel(
            provider: provider,
            updatesProvider: updatesProvider,
            appStateRepository: appStateRepository
        )
    }

}
