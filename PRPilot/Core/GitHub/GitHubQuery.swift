// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

enum GitHubQuery {

    static let viewer = """
    query AuthenticatedViewer {
      viewer { login }
    }
    """

    static let openPullRequests = """
    query OpenPullRequests($cursor: String) {
      viewer {
        pullRequests(states: [OPEN], first: 50, after: $cursor, orderBy: {field: CREATED_AT, direction: ASC}) {
          pageInfo { endCursor hasNextPage }
          nodes {
            id
            number
            title
            url
            state
            viewerDidAuthor
            createdAt
            updatedAt
            isDraft
            reviewDecision
            headRefOid
            repository { nameWithOwner viewerDefaultMergeMethod }
            openStatusEvents: timelineItems(last: 1, itemTypes: [REOPENED_EVENT, REVIEW_DISMISSED_EVENT]) {
              nodes {
                ... on ReopenedEvent { createdAt }
                ... on ReviewDismissedEvent { createdAt }
              }
            }
            changeRequests: reviews(first: 20, states: [CHANGES_REQUESTED]) {
              ...ChangeRequestPage
            }
            latestOpinionatedReviews(first: 10, writersOnly: true) {
              nodes { state submittedAt }
              pageInfo { endCursor hasNextPage }
            }
          }
        }
      }
    }
    \(changeRequestPage)
    """

    static let mergePullRequest = """
    mutation MergePullRequest($id: ID!, $head: GitObjectID!, $method: PullRequestMergeMethod!) {
      mergePullRequest(input: {pullRequestId: $id, expectedHeadOid: $head, mergeMethod: $method}) {
        pullRequest { id merged }
      }
    }
    """

    static let additionalReviews = """
    query AdditionalReviews($id: ID!, $cursor: String!) {
      node(id: $id) {
        ... on PullRequest {
          latestOpinionatedReviews(first: 100, writersOnly: true, after: $cursor) {
            nodes { state submittedAt }
            pageInfo { endCursor hasNextPage }
          }
        }
      }
    }
    """

    static let additionalChangeRequests = """
    query AdditionalChangeRequests($id: ID!, $cursor: String!) {
      node(id: $id) {
        ... on PullRequest {
          changeRequests: reviews(first: 100, after: $cursor, states: [CHANGES_REQUESTED]) {
            ...ChangeRequestPage
          }
        }
      }
    }
    \(changeRequestPage)
    """

    private static let changeRequestPage = """
    fragment ChangeRequestPage on PullRequestReviewConnection {
      nodes { id submittedAt }
      pageInfo { endCursor hasNextPage }
    }
    """

}
