// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import SwiftUI

extension PullRequestStatus {

    var title: String {
        switch self {
        case .open:
            return Localizations.Status.open
        case .changesRequested:
            return Localizations.Status.changesRequested
        case .approved:
            return Localizations.Status.approved
        }
    }

    var symbolName: String {
        switch self {
        case .open:
            return CommonConstants.appSymbol
        case .changesRequested:
            return "exclamationmark.circle.fill"
        case .approved:
            return "checkmark.circle.fill"
        }
    }

    var color: Color {
        accentColor?.color ?? .secondary
    }

    var accentColor: ColorAsset? {
        switch self {
        case .open:
            return nil
        case .changesRequested:
            return Colors.failure
        case .approved:
            return Colors.success
        }
    }

}
