// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

extension MonitoringError {

    var message: String {
        switch self {
        case .duplicateToken:
            return Localizations.Error.duplicateToken
        case .keychain:
            return Localizations.Error.keychain
        case .github(.unauthorized):
            return Localizations.Error.unauthorized
        case .github(.accessDenied):
            return Localizations.Error.accessDenied
        case .github(.rateLimited(let until)):
            return Localizations.Error.rateLimited(until.formatted(date: .omitted, time: .shortened))
        case .github(.networkUnavailable):
            return Localizations.Error.network
        case .github(.unavailable):
            return Localizations.Error.unavailable
        case .github(.mergeAccessDenied(let repository)):
            return Localizations.Merge.accessDenied(repository)
        case .github(.mergeHeadChanged):
            return Localizations.Merge.headChanged
        case .github(.mergeUnavailable):
            return Localizations.Merge.unavailable
        case .github(.mergeRejected(let message)):
            return message
        case .github(.invalidResponse):
            return Localizations.Error.response
        }
    }

}
