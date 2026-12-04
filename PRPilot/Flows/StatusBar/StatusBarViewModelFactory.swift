// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

enum StatusBarViewModelFactory {

    @MainActor
    static func build() -> StatusBarViewModel {
        @Dependency
        var provider: PullRequestsProviderProtocol
        @RepositoryDependency
        var appStateRepository: AppStateRepository

        return StatusBarViewModel(provider: provider, appStateRepository: appStateRepository)
    }

}
