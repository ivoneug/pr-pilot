// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

struct PullRequest: Identifiable, Equatable {

    let id: String
    let number: Int
    let title: String
    let url: URL
    let repository: String
    let updatedAt: Date
    let isDraft: Bool
    let headRefOid: String
    let mergeMethod: String
    let status: PullRequestStatus
    var statusSince: Date?
    let changeRequests: [PullRequestChangeRequest]

    var canMerge: Bool { status == .approved && !isDraft }

}

enum PullRequestStatus: CaseIterable, Identifiable {

    case open
    case changesRequested
    case approved

    var id: Self { self }

}

struct PullRequestChangeRequest: Identifiable, Equatable {

    let id: String
    let submittedAt: Date?

}

enum PullRequestReviewUpdate: Equatable {

    case approved(PullRequest)
    case changesRequested(PullRequest, reviewID: PullRequestChangeRequest.ID)

}
