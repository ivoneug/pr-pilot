// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Combine
import Foundation

@MainActor
final class StatusBarViewModel: ObservableObject {

    // MARK: - Properties
    @Published private(set) var state: PullRequestMonitoringState
    private let provider: PullRequestsProviderProtocol
    private let updatesProvider: AppUpdatesProviderProtocol
    private let appStateRepository: AppStateRepository
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Computed properties
    var tooltip: String {
        var lines = [CommonConstants.appName]
        if !state.accountNames.isEmpty {
            lines.append(state.accountNames)
        }
        if let summary = state.snapshot?.summary {
            for status in PullRequestStatus.allCases {
                lines.append(Localizations.Menu.count(status.title, summary.count(for: status).formatted()))
            }
        } else if state.isRefreshing {
            lines.append(Localizations.Panel.loading)
        } else if !state.hasCredential {
            lines.append(Localizations.Panel.connect)
        }
        if let error = state.refreshError ?? state.connectionError {
            lines.append(error.message)
        }
        return lines.joined(separator: "\n")
    }

    var updateMenuTitle: String {
        if case .available(let update) = updatesProvider.state.availability {
            return Localizations.Updates.available(update.version.description)
        }
        return Localizations.Updates.check
    }

    // MARK: - Init/Deinit
    init(
        provider: PullRequestsProviderProtocol,
        updatesProvider: AppUpdatesProviderProtocol,
        appStateRepository: AppStateRepository
    ) {
        self.provider = provider
        self.updatesProvider = updatesProvider
        self.appStateRepository = appStateRepository
        state = provider.state
        bindPublishers()
    }

    // MARK: - Internal methods
    func showPanel() {
        appStateRepository.panelRequests.send(.show)
    }

    func showSettings() {
        appStateRepository.panelRequests.send(.settings)
    }

    func showUpdates() {
        showSettings()
        if case .available = updatesProvider.state.availability {
            return
        }
        updatesProvider.checkForUpdates()
    }

    func refresh() {
        provider.refresh()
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
