// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

struct AppVersion: Comparable, CustomStringConvertible {

    // MARK: - Properties
    private let components: [Int]

    // MARK: - Computed properties
    var description: String {
        components.map(String.init).joined(separator: ".")
    }

    // MARK: - Init/Deinit
    init?(_ value: String) {
        let version = value.hasPrefix("v") ? value.dropFirst() : value[...]
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        let components = parts.compactMap { part -> Int? in
            guard part.utf8.allSatisfy({ (48...57).contains($0) }) else {
                return nil
            }
            return Int(part)
        }
        guard parts.count == 3, components.count == parts.count else {
            return nil
        }
        self.components = components
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.components.lexicographicallyPrecedes(rhs.components)
    }

}

struct AppUpdate: Equatable {

    let version: AppVersion
    let packageURL: URL
    let packageSize: Int64
    let sha256: String

}

enum AppUpdateAvailability: Equatable {

    case noRelease
    case upToDate
    case missingPackage(AppVersion)
    case available(AppUpdate)

}

enum AppUpdateError: Error, Equatable {

    case invalidRelease
    case releaseUnavailable
    case downloadFailed
    case invalidPackage
    case installerUnavailable

}
