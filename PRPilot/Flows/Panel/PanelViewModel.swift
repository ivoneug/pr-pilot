// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Combine
import Foundation

@MainActor
final class PanelViewModel: ObservableObject {

    // MARK: - Properties
    @Published private(set) var state: PullRequestMonitoringState
    @Published private(set) var mergingID: PullRequest.ID?
    @Published var mergeError: String?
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

    func canMerge(_ request: PullRequest) -> Bool {
        mergingID == nil && provider.canMerge(request)
    }

    func merge(_ request: PullRequest) {
        guard mergingID == nil else {
            return
        }
        mergingID = request.id
        Task {
            defer { mergingID = nil }
            do {
                try await provider.merge(request)
            } catch {
                mergeError = MonitoringError(error).message
                provider.refresh()
            }
        }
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
