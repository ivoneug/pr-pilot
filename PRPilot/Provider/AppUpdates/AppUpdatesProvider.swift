// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Combine
import Foundation

@MainActor
final class AppUpdatesProvider {

    // MARK: - Properties
    let installedVersion: AppVersion?
    private(set) var state = AppUpdatesState() {
        didSet {
            if state != oldValue {
                changes.send()
            }
        }
    }
    private let changes = PassthroughSubject<Void, Never>()
    private let updateService: AppUpdateServiceProtocol
    private let installer: AppUpdateInstallerProtocol
    private let timerScheduler: TimerSchedulerProtocol
    private var timer: Timer?
    private var task: Task<Void, Never>?

    // MARK: - Init/Deinit
    init(
        installedVersion: AppVersion?,
        updateService: AppUpdateServiceProtocol,
        installer: AppUpdateInstallerProtocol,
        timerScheduler: TimerSchedulerProtocol
    ) {
        self.installedVersion = installedVersion
        self.updateService = updateService
        self.installer = installer
        self.timerScheduler = timerScheduler
    }

    // MARK: - Private methods
    private func startTask(
        activity: AppUpdatesState.Activity,
        fallbackError: AppUpdateError,
        action: @escaping @MainActor (AppUpdatesProvider) async throws -> Void
    ) {
        guard task == nil else {
            return
        }
        state = AppUpdatesState(activity: activity, availability: state.availability)
        task = Task { [weak self] in
            guard let self else {
                return
            }
            do {
                try await action(self)
            } catch {
                if !Task.isCancelled {
                    state.error = (error as? AppUpdateError) ?? fallbackError
                }
            }
            if !Task.isCancelled {
                task = nil
                state.activity = .idle
            }
        }
    }

}

// MARK: - AppUpdatesProviderProtocol
extension AppUpdatesProvider: AppUpdatesProviderProtocol {

    var publisher: AnyPublisher<Void, Never> {
        changes.eraseToAnyPublisher()
    }

    func start() {
        guard timer == nil else {
            return
        }
        timer = timerScheduler.makeTimer(timeInterval: Constants.checkInterval, repeats: true) { [weak self] in
            self?.checkForUpdates()
        }
        checkForUpdates()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        task?.cancel()
        task = nil
        state.activity = .idle
    }

    func checkForUpdates() {
        guard let installedVersion else {
            state.error = .invalidRelease
            return
        }
        startTask(activity: .checking, fallbackError: .releaseUnavailable) { provider in
            let availability = try await provider.updateService.check(installed: installedVersion)
            try Task.checkCancellation()
            provider.state.availability = availability
        }
    }

    func installUpdate() {
        guard case .available(let update) = state.availability else {
            return
        }
        startTask(activity: .downloading, fallbackError: .downloadFailed) { provider in
            let package = try await provider.updateService.download(update)
            do {
                try Task.checkCancellation()
                try await provider.installer.open(package)
            } catch {
                try? FileManager.default.removeItem(at: package)
                throw error
            }
        }
    }

}

private enum Constants {
    static let checkInterval: TimeInterval = 6 * 60 * 60
}
