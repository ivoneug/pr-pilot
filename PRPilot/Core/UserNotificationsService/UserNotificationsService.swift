// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation
import OSLog
import UserNotifications

@MainActor
final class UserNotificationsService {

    // MARK: - Properties
    private let center: UNUserNotificationCenter

    // MARK: - Init/Deinit
    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    // MARK: - Internal methods
    static func makeReviewRequest(for update: PullRequestReviewUpdate) -> UNNotificationRequest {
        let pullRequest: PullRequest
        let title: String
        let identifier: String
        switch update {
        case .changesRequested(let request, let reviewID):
            pullRequest = request
            title = Localizations.Notification.changesRequested
            identifier = "review-\(reviewID)"
        case .approved(let request):
            pullRequest = request
            title = Localizations.Notification.approved
            identifier = UUID().uuidString
        }

        let content = UNMutableNotificationContent()
        content.title = title
        content.subtitle = Localizations.Notification.pullRequest(pullRequest.repository, pullRequest.number.formatted())
        content.body = pullRequest.title
        content.sound = .default
        content.threadIdentifier = pullRequest.repository
        content.userInfo = [Constants.pullRequestURLKey: pullRequest.url.absoluteString]
        return UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
    }

    nonisolated static func reviewURL(in userInfo: [AnyHashable: Any]) -> URL? {
        guard let value = userInfo[Constants.pullRequestURLKey] as? String,
              let url = URL(string: value),
              url.scheme == "https",
              url.host(percentEncoded: false) == Constants.gitHubHost else {
            return nil
        }
        let components = url.pathComponents
        guard components.count == 5, components[3] == "pull", let number = Int(components[4]), number > 0 else {
            return nil
        }
        return url
    }

}

// MARK: - UserNotificationsServiceProtocol
extension UserNotificationsService: UserNotificationsServiceProtocol {

    func permission() async -> ReviewNotificationPermission {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional:
            return .allowed
        case .notDetermined:
            return .notDetermined
        case .denied:
            return .denied
        @unknown default:
            return .denied
        }
    }

    func requestPermission() async throws {
        _ = try await center.requestAuthorization(options: [.alert, .sound])
    }

    func postReviewUpdates(_ updates: [PullRequestReviewUpdate]) async {
        guard !updates.isEmpty, await permission() == .allowed else {
            return
        }
        for update in updates {
            guard !Task.isCancelled else {
                return
            }
            let request = Self.makeReviewRequest(for: update)
            do {
                try await center.add(request)
            } catch {
                Constants.logger.error("Could not schedule a review notification: \(error.localizedDescription, privacy: .private)")
            }
        }
    }

}

private enum Constants {
    static let gitHubHost = "github.com"
    static let pullRequestURLKey = "pullRequestURL"
    static let logger = Logger(subsystem: "dev.ivon.PRPilot", category: "ReviewNotifications")
}
