// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Combine
import Foundation

@MainActor
final class SettingsViewModel: ObservableObject, Identifiable {

    // MARK: - Properties
    @Published private(set) var state: PullRequestMonitoringState
    @Published private(set) var launchesAtLogin: Bool
    @Published private(set) var loginItemError: String?
    @Published private(set) var notificationPermission: ReviewNotificationPermission?
    @Published private(set) var isRequestingNotificationPermission = false
    @Published private(set) var notificationPermissionError: String?
    private let provider: PullRequestsProviderProtocol
    private let loginItemService: LoginItemServiceProtocol
    private let userNotificationsService: UserNotificationsServiceProtocol
    private let navigation: CurrentValueSubject<RootCoordinator.NavigationEvent?, Never>
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Init/Deinit
    init(
        provider: PullRequestsProviderProtocol,
        loginItemService: LoginItemServiceProtocol,
        userNotificationsService: UserNotificationsServiceProtocol,
        navigation: CurrentValueSubject<RootCoordinator.NavigationEvent?, Never>
    ) {
        self.provider = provider
        self.loginItemService = loginItemService
        self.userNotificationsService = userNotificationsService
        self.navigation = navigation
        state = provider.state
        launchesAtLogin = loginItemService.isEnabled
        bindPublishers()
    }

    // MARK: - Internal methods
    func connect(token: String) {
        provider.connect(token: token)
    }

    func disconnect() {
        provider.disconnect()
    }

    func clearConnectionError() {
        provider.clearConnectionError()
    }

    func setLaunchesAtLogin(_ isEnabled: Bool) {
        do {
            try loginItemService.setEnabled(isEnabled)
            loginItemError = nil
        } catch {
            loginItemError = Localizations.Settings.loginItemError
        }
        launchesAtLogin = loginItemService.isEnabled
    }

    func refreshNotificationPermission() async {
        guard !isRequestingNotificationPermission else {
            return
        }
        let permission = await userNotificationsService.permission()
        if !isRequestingNotificationPermission {
            notificationPermission = permission
        }
    }

    func requestNotificationPermission() async {
        guard notificationPermission == .notDetermined, !isRequestingNotificationPermission else {
            return
        }
        isRequestingNotificationPermission = true
        notificationPermissionError = nil
        defer { isRequestingNotificationPermission = false }

        do {
            try await userNotificationsService.requestPermission()
        } catch {
            notificationPermissionError = Localizations.Settings.Notifications.error
        }
        notificationPermission = await userNotificationsService.permission()
    }

    func back() {
        navigation.send(.main)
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
