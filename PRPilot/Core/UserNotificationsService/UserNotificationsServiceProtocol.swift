// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

enum ReviewNotificationPermission: Equatable {
    case notDetermined
    case allowed
    case denied
}

@MainActor
protocol UserNotificationsServiceProtocol: AnyObject {

    func permission() async -> ReviewNotificationPermission
    func requestPermission() async throws
    func postReviewUpdates(_ updates: [PullRequestReviewUpdate]) async

}
