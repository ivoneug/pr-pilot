// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Combine
import Foundation

@MainActor
final class PanelViewModel: ObservableObject {

    // MARK: - Properties
    @Published private(set) var state: PullRequestMonitoringState
    private let provider: PullRequestsProviderProtocol
    private let navigation: CurrentValueSubject<RootCoordinator.NavigationEvent?, Never>
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Init/Deinit
    init(
        provider: PullRequestsProviderProtocol,
        navigation: CurrentValueSubject<RootCoordinator.NavigationEvent?, Never>
    ) {
        self.provider = provider
        self.navigation = navigation
        state = provider.state
        bindPublishers()
    }

    // MARK: - Internal methods
    func refresh() {
        provider.refresh()
    }

    func showSettings() {
        navigation.send(.settings)
    }

    func toggleWindow(isDetached: Bool) {
        navigation.send(isDetached ? .attach : .detach)
    }

    // MARK: - Private methods
    private func bindPublishers() {
        provider.publisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                guard let self else {
                    return
                }
                state = provider.state
            }
            .store(in: &cancellables)
    }

}
