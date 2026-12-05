// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

struct GitHubResponseDTO<Response: Decodable>: Decodable {

    struct APIError: Decodable {
        let type: String?
        let message: String?
    }

    // MARK: - Properties
    let data: Response?
    let errors: [APIError]

    // MARK: - Init/Deinit
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        errors = try container.decodeIfPresent([APIError].self, forKey: .errors) ?? []
        data = errors.isEmpty ? try container.decodeIfPresent(Response.self, forKey: .data) : nil
    }

    private enum CodingKeys: String, CodingKey {
        case data
        case errors
    }

}

struct GitHubMergeResponseDTO: Decodable {

    struct Payload: Decodable {
        struct Request: Decodable {
            let id: String
            let merged: Bool
        }

        let pullRequest: Request
    }

    let mergePullRequest: Payload

}

struct GitHubViewerResponseDTO: Decodable {

    struct Viewer: Decodable {
        let login: String
    }

    let viewer: Viewer

}

struct GitHubPullRequestsResponseDTO: Decodable {

    struct Viewer: Decodable {
        let pullRequests: Connection
    }

    struct Connection: Decodable {
        let nodes: [GitHubPullRequestDTO?]
        let pageInfo: GitHubPageInfoDTO
    }

    let viewer: Viewer

}

struct GitHubReviewResponseDTO: Decodable {

    struct Node: Decodable {
        let latestOpinionatedReviews: GitHubReviewConnectionDTO?
    }

    let node: Node?

}

struct GitHubChangeRequestsResponseDTO: Decodable {

    struct Node: Decodable {
        let changeRequests: GitHubChangeRequestsConnectionDTO?
    }

    let node: Node?

}

struct GitHubPageInfoDTO: Decodable {

    let endCursor: String?
    let hasNextPage: Bool

}
