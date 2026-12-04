// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import SwiftUI

struct RootCoordinatorView: View {

    // MARK: - Properties
    @ObservedObject var coordinator: RootCoordinator

    // MARK: - Layout
    var body: some View {
        NavigationStack {
            PanelView(viewModel: coordinator.panelViewModel, isDetached: coordinator.isDetached)
                .navigation(model: $coordinator.settingsViewModel) {
                    SettingsView(viewModel: $0)
                }
        }
        .toolbar(.hidden, for: .windowToolbar)
        .frame(
            minWidth: CommonConstants.panelWidth,
            maxWidth: .infinity,
            minHeight: CommonConstants.panelHeight,
            maxHeight: .infinity
        )
    }

}
