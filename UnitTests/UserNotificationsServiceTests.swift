// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

@testable import PRPilot

import Foundation
import XCTest

final class UserNotificationsServiceTests: XCTestCase {

    @MainActor
    func testReviewNotificationOpensThePullRequestOnGitHub() throws {
        let pullRequest = try makePullRequest(status: .approved)
        let updates: [(PullRequestReviewUpdate, String)] = [
            (.approved(pullRequest), Localizations.Notification.approved),
            (.changesRequested(pullRequest, reviewID: "review-a"), Localizations.Notification.changesRequested)
        ]
        for (update, title) in updates {
            let notification = UserNotificationsService.makeReviewRequest(for: update)

            XCTAssertEqual(notification.content.title, title)
            XCTAssertEqual(notification.content.body, pullRequest.title)
            XCTAssertEqual(notification.content.threadIdentifier, pullRequest.repository)
            XCTAssertEqual(UserNotificationsService.reviewURL(in: notification.content.userInfo), pullRequest.url)
            XCTAssertNotNil(notification.content.sound)
            XCTAssertNil(notification.trigger)
        }
    }

    @MainActor
    func testEachChangeRequestHasItsOwnNotificationIdentifier() throws {
        let pullRequest = try makePullRequest(status: .changesRequested)
        let first = UserNotificationsService.makeReviewRequest(for: .changesRequested(pullRequest, reviewID: "review-a"))
        let second = UserNotificationsService.makeReviewRequest(for: .changesRequested(pullRequest, reviewID: "review-b"))

        XCTAssertEqual(first.identifier, "review-review-a")
        XCTAssertEqual(second.identifier, "review-review-b")
    }

    private func makePullRequest(status: PullRequestStatus) throws -> PullRequest {
        PullRequest(
            id: "pr-4",
            number: 4,
            title: "Update pull request list",
            url: try XCTUnwrap(URL(string: "https://github.com/example/project/pull/4")),
            repository: "example/project",
            updatedAt: Date(timeIntervalSince1970: 0),
            isDraft: false,
            headRefOid: "fixture-head",
            mergeMethod: "SQUASH",
            status: status,
            statusSince: nil,
            changeRequests: []
        )
    }

}
