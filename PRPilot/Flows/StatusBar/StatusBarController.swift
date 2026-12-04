// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import AppKit
import Combine
import SwiftUI

@MainActor
final class StatusBarController: NSObject {

    // MARK: - Properties
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let iconOverlay = StatusIconOverlay(frame: .zero)
    private let viewModel: StatusBarViewModel
    private let coordinator: RootCoordinator
    private let menuBuilder: StatusMenuBuilder
    private let appStateRepository: AppStateRepository
    private var window: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Init/Deinit
    init(viewModel: StatusBarViewModel, coordinator: RootCoordinator, appStateRepository: AppStateRepository) {
        self.viewModel = viewModel
        self.coordinator = coordinator
        self.appStateRepository = appStateRepository
        menuBuilder = StatusMenuBuilder(viewModel: viewModel)
        super.init()

        configureStatusItem()
        configurePopover()
        bindPublishers()
    }

    // MARK: - Private methods
    private func configureStatusItem() {
        guard let button = statusItem.button else {
            return
        }
        button.target = self
        button.action = #selector(handleClick)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.imagePosition = .imageOnly

        iconOverlay.frame = button.bounds
        iconOverlay.autoresizingMask = [.width, .height]
        iconOverlay.imageAlignment = .alignCenter
        iconOverlay.imageScaling = .scaleNone
        iconOverlay.setAccessibilityElement(false)
        iconOverlay.onAppearanceChange = { [weak self] in
            self?.render()
        }
        button.addSubview(iconOverlay)
        render()
    }

    private func configurePopover() {
        popover.behavior = .transient
        popover.contentSize = NSSize(width: CommonConstants.panelWidth, height: CommonConstants.panelHeight)
        popover.contentViewController = NSHostingController(rootView: RootCoordinatorView(coordinator: coordinator))
    }

    private func bindPublishers() {
        viewModel.$state
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.render()
            }
            .store(in: &cancellables)

        appStateRepository.panelRequests
            .receive(on: DispatchQueue.main)
            .sink { [weak self] request in
                if request == .settings {
                    self?.coordinator.showSettings()
                }
                self?.showPanel()
            }
            .store(in: &cancellables)

        coordinator.$isDetached
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isDetached in
                if isDetached {
                    self?.detach()
                } else if self?.window?.isVisible == true {
                    self?.window?.close()
                    self?.showPanel()
                }
            }
            .store(in: &cancellables)
    }

    @objc private func handleClick() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            showPanel()
        }
    }

    private func showMenu() {
        popover.performClose(nil)
        statusItem.menu = menuBuilder.makeMenu()
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    private func showPanel() {
        NSApp.activate()
        if let window, coordinator.isDetached {
            window.makeKeyAndOrderFront(nil)
            return
        }
        guard !popover.isShown, let button = statusItem.button else {
            return
        }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func detach() {
        popover.performClose(nil)
        let window = window ?? makeWindow()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: RootCoordinatorView(coordinator: coordinator)))
        window.title = CommonConstants.appName
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: CommonConstants.panelWidth, height: CommonConstants.panelHeight))
        window.setFrameAutosaveName(Constants.windowAutosaveName)
        window.delegate = self
        return window
    }

    private func render() {
        guard let button = statusItem.button else {
            return
        }
        let icon = StatusIconRenderer.icon(
            summary: viewModel.state.snapshot?.summary,
            hasError: viewModel.state.refreshError != nil || viewModel.state.connectionError == .keychain,
            appearance: iconOverlay.effectiveAppearance
        )
        button.image = icon.template
        iconOverlay.image = icon.colors
        button.toolTip = viewModel.tooltip
        button.setAccessibilityLabel(viewModel.tooltip)
    }

}

// MARK: - NSWindowDelegate
extension StatusBarController: NSWindowDelegate {

    func windowWillClose(_ notification: Notification) {
        if coordinator.isDetached {
            coordinator.windowClosed()
        }
    }

}

private enum Constants {
    static let windowAutosaveName = "PRPilot.PanelWindow"
}
