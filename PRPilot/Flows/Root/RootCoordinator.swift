// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Combine

@MainActor
final class RootCoordinator: ObservableObject {

    // MARK: - Nested types
    enum NavigationEvent {
        case main
        case settings
        case detach
        case attach
    }

    // MARK: - Properties
    let panelViewModel: PanelViewModel
    @Published var settingsViewModel: SettingsViewModel?
    @Published private(set) var isDetached = false
    private let navigation = CurrentValueSubject<NavigationEvent?, Never>(nil)
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Init/Deinit
    init() {
        panelViewModel = PanelViewModelFactory.build(with: navigation)
        bindPublishers()
    }

    // MARK: - Internal methods
    func showSettings() {
        navigation.send(.settings)
    }

    func windowClosed() {
        navigation.send(.attach)
    }

    // MARK: - Private methods
    private func bindPublishers() {
        navigation
            .sink { [weak self] event in
                guard let self, let event else {
                    return
                }
                switch event {
                case .main:
                    settingsViewModel = nil
                case .settings:
                    if settingsViewModel == nil {
                        settingsViewModel = SettingsViewModelFactory.build(with: navigation)
                    }
                case .detach:
                    isDetached = true
                case .attach:
                    isDetached = false
                }
            }
            .store(in: &cancellables)
    }

}
