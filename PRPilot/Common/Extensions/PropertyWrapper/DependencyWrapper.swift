// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

@propertyWrapper
struct Dependency<T> {

    // MARK: - Properties
    @MainActor
    var wrappedValue: T {
        ProviderLocator.resolve(T.self)
    }

    // MARK: - Init/Deinit
    init() {}

}

@propertyWrapper
struct RepositoryDependency<T> {

    // MARK: - Properties
    @MainActor
    var wrappedValue: T {
        RepositoryLocator.resolve(T.self)
    }

    // MARK: - Init/Deinit
    init() {}

}
