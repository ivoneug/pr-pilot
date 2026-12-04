// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Combine

@MainActor
protocol PullRequestsProviderProtocol: AnyObject {

    var state: PullRequestMonitoringState { get }
    var publisher: AnyPublisher<Void, Never> { get }

    func start()
    func stop()
    func refresh()
    func refreshAutomatically()
    func connect(token: String)
    func disconnect()
    func clearConnectionError()

}
