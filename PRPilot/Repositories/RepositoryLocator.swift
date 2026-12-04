// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

enum RepositoryLocator: ServiceLocatorProtocol {

    // MARK: - Properties
    private static let locator: Resolver = ServiceResolver()
        .register(AppStateRepository.self) { _ in AppStateRepository() }

    // MARK: - Internal methods
    static func resolve<Service>(_ type: Service.Type) -> Service {
        locator.resolve(type)
    }

}
