// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

struct PullRequestSnapshot: Equatable {

    let summary: PullRequestSummary
    let groups: [PullRequestGroup]
    let updatedAt: Date

    init(
        pullRequests: [PullRequest],
        updatedAt: Date,
        previous: Self? = nil
    ) {
        let previousApprovals = (previous?.groups ?? [])
            .flatMap(\.pullRequests)
            .filter { $0.status == .approved }
            .reduce(into: [PullRequest.ID: Date]()) { dates, request in
                dates[request.id] = request.statusSince
            }
        let requests = pullRequests.map { request in
            var request = request
            if request.status == .approved, let date = previousApprovals[request.id] {
                request.statusSince = date
            }
            return request
        }

        summary = PullRequestSummary(pullRequests: requests)
        groups = Dictionary(grouping: requests, by: \.repository)
            .map { repository, requests in
                PullRequestGroup(repository: repository, pullRequests: requests.sorted {
                    if $0.updatedAt == $1.updatedAt {
                        return $0.number > $1.number
                    }
                    return $0.updatedAt > $1.updatedAt
                })
            }
            .sorted { $0.repository.localizedStandardCompare($1.repository) == .orderedAscending }
        self.updatedAt = updatedAt
    }

}

struct PullRequestGroup: Identifiable, Equatable {

    let repository: String
    let pullRequests: [PullRequest]

    var id: String { repository }

}

struct PullRequestSummary: Equatable {

    // MARK: - Properties
    private let counts: [PullRequestStatus: Int]

    // MARK: - Computed properties
    var total: Int { counts.values.reduce(.zero, +) }

    // MARK: - Init/Deinit
    init(pullRequests: [PullRequest]) {
        counts = pullRequests.reduce(into: [:]) { counts, request in
            counts[request.status, default: .zero] += 1
        }
    }

    // MARK: - Internal methods
    func count(for status: PullRequestStatus) -> Int {
        counts[status, default: .zero]
    }

}
