// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import AppKit
import Combine

final class StatusBarAppDelegateProxy: NSObject {

    // MARK: - Property wrappers
    @Dependency private var provider: PullRequestsProviderProtocol
    @Dependency private var updatesProvider: AppUpdatesProviderProtocol
    @RepositoryDependency private var appStateRepository: AppStateRepository

    // MARK: - Properties
    private var controller: StatusBarController?
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Private methods
    private func bindPublishers() {
        NSWorkspace.shared.notificationCenter
            .publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.provider.refreshAutomatically()
            }
            .store(in: &cancellables)
    }

}

// MARK: - NSApplicationDelegate
extension StatusBarAppDelegateProxy: NSApplicationDelegate {

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !AppInfo.isRunningTests else {
            return
        }
        controller = StatusBarController(
            viewModel: StatusBarViewModelFactory.build(),
            coordinator: RootCoordinator(),
            appStateRepository: appStateRepository
        )
        bindPublishers()
        provider.start()
        updatesProvider.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard !AppInfo.isRunningTests else {
            return
        }
        provider.stop()
        updatesProvider.stop()
    }

}
