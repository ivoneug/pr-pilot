// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Combine

enum PanelViewModelFactory {

    @MainActor
    static func build(with navigation: CurrentValueSubject<RootCoordinator.NavigationEvent?, Never>) -> PanelViewModel {
        @Dependency
        var provider: PullRequestsProviderProtocol

        return PanelViewModel(provider: provider, navigation: navigation)
    }

}
