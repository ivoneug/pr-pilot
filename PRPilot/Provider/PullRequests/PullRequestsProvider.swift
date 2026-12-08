// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Combine
import Foundation

@MainActor
final class PullRequestsProvider {

    // MARK: - Properties
    private(set) var state = PullRequestMonitoringState() {
        didSet {
            if state != oldValue {
                changes.send()
            }
        }
    }
    private let changes = PassthroughSubject<Void, Never>()
    private let gitHubService: GitHubServiceProtocol
    private let keychainService: KeychainServiceProtocol
    private let timerScheduler: TimerSchedulerProtocol
    private let userNotificationsService: UserNotificationsServiceProtocol
    private var sources: [Source] = []
    private var requestOwners: [PullRequest.ID: Source] = [:]
    private var credentialsLoaded = false
    private var timer: Timer?
    private var connectionTask: Task<Void, Never>?
    private var observedChangeRequests: Set<PullRequestChangeRequest.ID> = []

    // MARK: - Init/Deinit
    init(
        gitHubService: GitHubServiceProtocol,
        keychainService: KeychainServiceProtocol,
        timerScheduler: TimerSchedulerProtocol,
        userNotificationsService: UserNotificationsServiceProtocol
    ) {
        self.gitHubService = gitHubService
        self.keychainService = keychainService
        self.timerScheduler = timerScheduler
        self.userNotificationsService = userNotificationsService
    }

    // MARK: - Private methods
    private func restoreCredentials() throws {
        guard !credentialsLoaded else {
            return
        }
        sources = try keychainService.readCredentials().map { Source(credential: $0) }
        credentialsLoaded = true
        state.connectionError = nil
        publishSnapshot()
    }

    private func refresh(automatically: Bool) {
        do {
            try restoreCredentials()
            for source in sources {
                scheduleRefresh(source, automatically: automatically)
            }
            state.isRefreshing = sources.contains { $0.task != nil }
        } catch {
            state.connectionError = MonitoringError(error)
        }
    }

    private func scheduleRefresh(_ source: Source, automatically: Bool) {
        guard source.task == nil else {
            return
        }
        if case .github(.rateLimited(let until)) = source.connection.refreshError, until > Date() {
            return
        }
        if automatically && source.connection.refreshError == .github(.unauthorized) {
            return
        }
        source.task = Task { [weak self] in
            await self?.loadPullRequests(for: source)
        }
    }

    private func loadPullRequests(for source: Source) async {
        defer {
            if !Task.isCancelled {
                source.task = nil
                state.isRefreshing = sources.contains { $0.task != nil }
            }
        }
        do {
            let token = source.credential.token
            if source.connection.login == nil {
                let login = try await gitHubService.authenticatedLogin(token: token)
                try Task.checkCancellation()
                source.connection.login = login
            }
            let startedAt = Date()
            let requests = try await gitHubService.openPullRequests(token: token)
            try Task.checkCancellation()
            let previous = source.snapshot
            let snapshot = PullRequestSnapshot(pullRequests: requests, updatedAt: Date(), refreshStartedAt: startedAt, previous: previous)
            let previousList = state.snapshot
            source.snapshot = snapshot
            source.connection.refreshError = nil
            publishSnapshot()
            let updates = state.snapshot?.reviewUpdates(
                since: previousList,
                previousSource: previous,
                observedChangeRequests: &observedChangeRequests
            ) ?? []
            if !updates.isEmpty {
                await userNotificationsService.postReviewUpdates(updates)
            }
        } catch {
            guard !Task.isCancelled else {
                return
            }
            source.connection.refreshError = MonitoringError(error)
            publishSnapshot()
        }
    }

    private func publishSnapshot() {
        var requests: [PullRequest.ID: PullRequest] = [:]
        var owners: [PullRequest.ID: Source] = [:]
        // Traverse cached results first so healthy connections take precedence for overlapping PRs.
        let snapshots = sources.compactMap { source in source.snapshot.map { (source, $0) } }.sorted { lhs, rhs in
            let leftIsStale = lhs.0.connection.refreshError != nil
            let rightIsStale = rhs.0.connection.refreshError != nil
            if leftIsStale != rightIsStale {
                return leftIsStale
            }
            return lhs.1.updatedAt < rhs.1.updatedAt
        }
        for (source, snapshot) in snapshots {
            for request in snapshot.groups.flatMap(\.pullRequests) {
                if let existing = requests[request.id], let owner = owners[request.id],
                   (owner.connection.refreshError == nil) == (source.connection.refreshError == nil),
                   existing.updatedAt > request.updatedAt {
                    continue
                }
                requests[request.id] = request
                owners[request.id] = source
            }
        }
        requestOwners = owners
        var updated = state
        updated.connections = sources.map(\.connection)
        updated.isRefreshing = sources.contains { $0.task != nil }
        updated.snapshot = snapshots.map { $0.1.updatedAt }.max().map {
            PullRequestSnapshot(pullRequests: Array(requests.values), updatedAt: $0, previous: state.snapshot)
        }
        state = updated
    }

    private func validateAndSave(_ credential: GitHubCredential, replacing id: UUID?) async {
        defer {
            if !Task.isCancelled {
                connectionTask = nil
                state.isConnecting = false
            }
        }
        do {
            let login = try await gitHubService.authenticatedLogin(token: credential.token)
            try Task.checkCancellation()
            let newSource = Source(credential: credential, login: login)
            var updated = sources
            if let id {
                guard let index = updated.firstIndex(where: { $0.credential.id == id }) else {
                    return
                }
                updated[index] = newSource
            } else {
                updated.append(newSource)
            }
            try keychainService.saveCredentials(updated.map(\.credential))
            sources.first { $0.credential.id == id }?.task?.cancel()
            sources = updated
            scheduleRefresh(newSource, automatically: false)
            publishSnapshot()
        } catch {
            guard !Task.isCancelled else {
                return
            }
            state.connectionError = MonitoringError(error)
        }
    }

    private func merge(_ request: PullRequest, using owner: Source) async throws {
        let alternatives = sources.filter { source in
            source !== owner &&
                owner.connection.login != nil &&
                source.connection.login == owner.connection.login &&
                source.snapshot?.groups.lazy.flatMap(\.pullRequests).contains { $0.id == request.id } == true
        }
        for source in [owner] + alternatives {
            try Task.checkCancellation()
            guard sources.contains(where: { $0 === source }), source.connection.refreshError == nil else {
                continue
            }
            guard state.snapshot?.groups.lazy.flatMap(\.pullRequests).contains(request) == true else {
                throw GitHubServiceError.mergeRejected(Localizations.Merge.changed)
            }
            do {
                try await gitHubService.merge(request, token: source.credential.token)
                return
            } catch GitHubServiceError.mergeAccessDenied {
                continue
            }
        }
        throw GitHubServiceError.mergeAccessDenied(repository: request.repository)
    }

}

// MARK: - PullRequestsProviderProtocol
extension PullRequestsProvider: PullRequestsProviderProtocol {

    var publisher: AnyPublisher<Void, Never> { changes.eraseToAnyPublisher() }

    func start() {
        guard timer == nil else {
            return
        }
        timer = timerScheduler.makeTimer(timeInterval: Constants.pollInterval, repeats: true) { [weak self] in
            self?.refreshAutomatically()
        }
        refresh()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        sources.forEach { $0.task?.cancel() }
        sources.removeAll()
        requestOwners.removeAll()
        credentialsLoaded = false
        connectionTask?.cancel()
        connectionTask = nil
        observedChangeRequests.removeAll()
        state = PullRequestMonitoringState()
    }

    func canMerge(_ request: PullRequest) -> Bool {
        guard request.canMerge, let source = requestOwners[request.id] else {
            return false
        }
        return source.connection.refreshError == nil
    }

    func merge(_ request: PullRequest) async throws {
        guard canMerge(request), let source = requestOwners[request.id] else {
            throw GitHubServiceError.mergeRejected(Localizations.Merge.changed)
        }
        try await merge(request, using: source)
        guard !sources.isEmpty else {
            return
        }
        for source in sources {
            source.task?.cancel()
            source.task = nil
            source.snapshot = source.snapshot?.removing(request.id)
        }
        publishSnapshot()
        refresh()
    }

    func refresh() {
        refresh(automatically: false)
    }

    func refreshAutomatically() {
        refresh(automatically: true)
    }

    func connect(token: String, name: String, replacing id: UUID?) {
        let candidate = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !candidate.isEmpty, connectionTask == nil else {
            return
        }
        if !credentialsLoaded {
            refresh()
            guard credentialsLoaded else {
                return
            }
        }
        guard !sources.contains(where: { $0.credential.token == candidate && $0.credential.id != id }) else {
            state.connectionError = .duplicateToken
            return
        }
        let credential = GitHubCredential(id: id ?? UUID(), token: candidate, name: name.trimmingCharacters(in: .whitespacesAndNewlines))
        state.connectionError = nil
        state.isConnecting = true
        connectionTask = Task { [weak self] in
            await self?.validateAndSave(credential, replacing: id)
        }
    }

    func disconnect(id: UUID) {
        guard let source = sources.first(where: { $0.credential.id == id }), connectionTask == nil else {
            return
        }
        do {
            let remaining = sources.filter { $0 !== source }
            try keychainService.saveCredentials(remaining.map(\.credential))
            source.task?.cancel()
            sources = remaining
            if sources.isEmpty {
                observedChangeRequests.removeAll()
            }
            state.connectionError = nil
            publishSnapshot()
        } catch {
            state.connectionError = MonitoringError(error)
        }
    }

    func clearConnectionError() {
        state.connectionError = nil
    }

}

@MainActor
private final class Source {

    let credential: GitHubCredential
    var connection: GitHubConnection
    var snapshot: PullRequestSnapshot?
    var task: Task<Void, Never>?

    init(credential: GitHubCredential, login: String? = nil) {
        self.credential = credential
        connection = GitHubConnection(id: credential.id, name: credential.name, login: login)
    }

}

private enum Constants {
    static let pollInterval: TimeInterval = 60
}
