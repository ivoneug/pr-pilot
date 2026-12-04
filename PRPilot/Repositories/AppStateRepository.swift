// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Combine

final class AppStateRepository {

    enum PanelRequest: Equatable {
        case show
        case settings
    }

    let panelRequests = PassthroughSubject<PanelRequest, Never>()

}
