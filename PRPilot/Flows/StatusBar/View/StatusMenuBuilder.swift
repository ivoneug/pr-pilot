// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import AppKit

@MainActor
final class StatusMenuBuilder {

    // MARK: - Properties
    private let viewModel: StatusBarViewModel

    // MARK: - Init/Deinit
    init(viewModel: StatusBarViewModel) {
        self.viewModel = viewModel
    }

    // MARK: - Internal methods
    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        menu.addItem(ClosureMenuItem(title: Localizations.Menu.showPanel, symbolName: "macwindow", handler: viewModel.showPanel))
        let refresh = ClosureMenuItem(title: Localizations.Action.refresh, symbolName: "arrow.clockwise", handler: viewModel.refresh)
        refresh.isEnabled = viewModel.state.hasCredential && !viewModel.state.isRefreshing
        menu.addItem(refresh)
        menu.addItem(ClosureMenuItem(title: Localizations.Menu.settings, symbolName: "gearshape", handler: viewModel.showSettings))
        menu.addItem(ClosureMenuItem(
            title: viewModel.updateMenuTitle,
            symbolName: "arrow.down.app",
            handler: viewModel.showUpdates
        ))
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(title: Localizations.Menu.quit, keyEquivalent: "q") {
            NSApp.terminate(nil)
        })
        return menu
    }

}
