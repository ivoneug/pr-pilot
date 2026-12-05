// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

struct GitHubPullRequestDTO: Decodable {

    struct Repository: Decodable {
        let nameWithOwner: String
        let viewerDefaultMergeMethod: String
    }

    let id: String
    let number: Int
    let title: String
    let url: URL
    let state: String
    let viewerDidAuthor: Bool
    let repository: Repository
    let createdAt: Date
    let updatedAt: Date
    let isDraft: Bool
    let headRefOid: String
    let reviewDecision: String?
    let changeRequests: GitHubChangeRequestsConnectionDTO?
    let latestOpinionatedReviews: GitHubReviewConnectionDTO?
    let openStatusEvents: GitHubOpenStatusEventsDTO?

}

struct GitHubReviewConnectionDTO: Decodable {

    struct Review: Decodable {
        let state: String
        let submittedAt: Date?
    }

    let nodes: [Review?]?
    let pageInfo: GitHubPageInfoDTO

}

struct GitHubChangeRequestsConnectionDTO: Decodable {

    struct Review: Decodable {
        let id: String
        let submittedAt: Date?
    }

    let nodes: [Review?]?
    let pageInfo: GitHubPageInfoDTO

}

struct GitHubOpenStatusEventsDTO: Decodable {

    struct Event: Decodable {
        let createdAt: Date
    }

    let nodes: [Event?]?

}
