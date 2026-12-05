// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Combine
import Foundation

@MainActor
protocol PullRequestsProviderProtocol: AnyObject {

    var state: PullRequestMonitoringState { get }
    var publisher: AnyPublisher<Void, Never> { get }

    func start()
    func stop()
    func refresh()
    func refreshAutomatically()
    func connect(token: String, name: String, replacing id: UUID?)
    func disconnect(id: UUID)
    func clearConnectionError()

}
