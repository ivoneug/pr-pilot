// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

struct GitHubConnection: Identifiable, Equatable {

    let id: UUID
    let name: String
    var login: String?
    var refreshError: MonitoringError?

}

struct PullRequestMonitoringState: Equatable {

    var connections: [GitHubConnection] = []
    var snapshot: PullRequestSnapshot?
    var isRefreshing = false
    var isConnecting = false
    var connectionError: MonitoringError?

    var hasCredential: Bool { !connections.isEmpty }
    var refreshError: MonitoringError? { connections.lazy.compactMap(\.refreshError).first }
    var accountNames: String {
        Set(connections.compactMap(\.login)).sorted().map { "@\($0)" }.joined(separator: ", ")
    }

}

enum MonitoringError: Error, Equatable {

    case github(GitHubServiceError)
    case keychain
    case duplicateToken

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
