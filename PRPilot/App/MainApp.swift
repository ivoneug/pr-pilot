// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import SwiftUI

@main
struct MainApp: App {

    // MARK: - Properties
    @NSApplicationDelegateAdaptor var delegate: AppDelegate

    // MARK: - Layout
    var body: some Scene {
        // The menu bar controller owns the app windows. The scene supplies text editing commands.
        Settings {
            EmptyView()
        }
        .commands {
            CommandGroup(replacing: .appSettings) {}
            CommandGroup(replacing: .newItem) {}
            TextEditingCommands()
        }
    }

}
