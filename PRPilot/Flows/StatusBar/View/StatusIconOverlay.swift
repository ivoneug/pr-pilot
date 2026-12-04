// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import AppKit

/// Leaves the status button's template tint and click handling to AppKit.
final class StatusIconOverlay: NSImageView {

    // MARK: - Properties
    var onAppearanceChange: (() -> Void)?

    // MARK: - Internal methods
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        onAppearanceChange?()
    }

}
