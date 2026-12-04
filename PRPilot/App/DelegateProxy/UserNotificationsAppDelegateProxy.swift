// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import AppKit
import UserNotifications

final class UserNotificationsAppDelegateProxy: NSObject {}

// MARK: - NSApplicationDelegate
extension UserNotificationsAppDelegateProxy: NSApplicationDelegate {

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !AppInfo.isRunningTests else {
            return
        }
        UNUserNotificationCenter.current().delegate = self
    }

}

// MARK: - UNUserNotificationCenterDelegate
extension UserNotificationsAppDelegateProxy: UNUserNotificationCenterDelegate {

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let url = UserNotificationsService.reviewURL(in: response.notification.request.content.userInfo) else {
            completionHandler()
            return
        }
        DispatchQueue.main.async {
            NSWorkspace.shared.open(url)
            completionHandler()
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

}
