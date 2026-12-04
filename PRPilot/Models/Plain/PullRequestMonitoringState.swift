// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

struct PullRequestMonitoringState: Equatable {

    var account: String?
    var hasCredential = false
    var snapshot: PullRequestSnapshot?
    var isRefreshing = false
    var isConnecting = false
    var refreshError: MonitoringError?
    var connectionError: MonitoringError?

}

enum MonitoringError: Error, Equatable {

    case github(GitHubServiceError)
    case keychain

    init(_ error: Error) {
        if let error = error as? GitHubServiceError {
            self = .github(error)
        } else if error is KeychainError {
            self = .keychain
        } else {
            self = .github(.invalidResponse)
        }
    }

}
