// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

extension GitHubPullRequestDTO {

    var resolvedStatus: PullRequestStatus? {
        switch reviewDecision {
        case "APPROVED":
            return .approved
        case "CHANGES_REQUESTED":
            return .changesRequested
        case "REVIEW_REQUIRED":
            return .open
        default:
            return nil
        }
    }

    func convertToPlain(
        status: PullRequestStatus,
        approvedAt: Date?,
        changeRequests: [PullRequestChangeRequest]
    ) -> PullRequest {
        let statusSince: Date?
        switch status {
        case .open:
            statusSince = openStatusEvents?.nodes?.compactMap { $0?.createdAt }.max() ?? createdAt
        case .changesRequested:
            statusSince = changeRequests.compactMap(\.submittedAt).max()
        case .approved:
            statusSince = approvedAt
        }

        return PullRequest(
            id: id,
            number: number,
            title: title,
            url: url,
            repository: repository.nameWithOwner,
            updatedAt: updatedAt,
            isDraft: isDraft,
            headRefOid: headRefOid,
            mergeMethod: repository.viewerDefaultMergeMethod,
            status: status,
            statusSince: statusSince,
            changeRequests: changeRequests
        )
    }

}

extension GitHubReviewConnectionDTO {

    var status: PullRequestStatus {
        if nodes?.contains(where: { $0?.state == "CHANGES_REQUESTED" }) == true {
            return .changesRequested
        }
        if nodes?.contains(where: { $0?.state == "APPROVED" }) == true {
            return .approved
        }
        return .open
    }

    var latestApprovalAt: Date? {
        nodes?
            .compactMap { $0 }
            .filter { $0.state == "APPROVED" }
            .compactMap(\.submittedAt)
            .max()
    }

}

extension GitHubChangeRequestsConnectionDTO.Review {

    func convertToPlain() -> PullRequestChangeRequest {
        PullRequestChangeRequest(id: id, submittedAt: submittedAt)
    }

}
