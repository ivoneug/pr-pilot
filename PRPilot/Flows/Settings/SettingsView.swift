// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import AppKit
import SwiftUI

struct SettingsView: View {

    // MARK: - Properties
    @ObservedObject var viewModel: SettingsViewModel
    @State private var token = ""
    @State private var name = ""
    @State private var editor: TokenEditor?

    // MARK: - Layout
    var body: some View {
        VStack(spacing: .zero) {
            HStack(spacing: Margin.x3) {
                SymbolButton(symbolName: "chevron.left", help: Localizations.Action.back, action: viewModel.back)
                Text(Localizations.Menu.settings)
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
            }
            .padding(.horizontal, Margin.x7)
            .padding(.vertical, Margin.x6)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: Margin.x8) {
                    accountSection
                    UpdatesSettingsView(viewModel: viewModel)
                    notificationsSection
                    startupSection
                }
                .padding(Margin.x7)
            }
        }
        .background(.regularMaterial)
        .task {
            await viewModel.refreshNotificationPermission()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task {
                await viewModel.refreshNotificationPermission()
            }
        }
        .onChange(of: viewModel.state.isConnecting) { wasConnecting, isConnecting in
            if wasConnecting && !isConnecting && viewModel.state.connectionError == nil {
                edit(nil)
            }
        }
    }

    private var accountSection: some View {
        VStack(alignment: .leading, spacing: Margin.x5) {
            Label(Localizations.Settings.tokens, systemImage: "key")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            ForEach(Array(viewModel.state.connections.enumerated()), id: \.element.id) { index, connection in
                VStack(alignment: .leading, spacing: Margin.x3) {
                    Text(connection.name.isEmpty ? Localizations.Settings.numberedToken(index + 1) : connection.name)
                        .font(.subheadline.weight(.medium))
                    if let login = connection.login {
                        Text("@\(login)").foregroundStyle(.secondary)
                    }
                    if let error = connection.refreshError {
                        errorLabel(error)
                    }
                    if editor == .replace(connection.id) {
                        tokenForm
                    } else {
                        HStack(spacing: Margin.x4) {
                            Button(Localizations.Settings.replaceToken) {
                                edit(.replace(connection.id), name: connection.name)
                            }
                            Button(Localizations.Settings.disconnect, role: .destructive) {
                                viewModel.disconnect(id: connection.id)
                            }
                        }
                        .disabled(viewModel.state.isConnecting)
                    }
                }
                Divider()
            }
            if !viewModel.state.hasCredential || editor == .add {
                tokenForm
            } else if editor == nil {
                Button(Localizations.Settings.addToken) { edit(.add) }
            }
            if let error = viewModel.state.connectionError {
                errorLabel(error)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Margin.x6)
        .background(Colors.cardBackground.color, in: RoundedRectangle(cornerRadius: Margin.x5))
    }

    private func errorLabel(_ error: MonitoringError) -> some View {
        Label(error.message, systemImage: "exclamationmark.triangle")
            .font(.caption)
            .foregroundStyle(Colors.warning.color)
    }

    private var tokenForm: some View {
        VStack(alignment: .leading, spacing: Margin.x4) {
            Text(Localizations.Settings.tokenDetails)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            TextField(Localizations.Settings.tokenName, text: $name)
                .textFieldStyle(.roundedBorder)
                .disabled(viewModel.state.isConnecting)

            SecureField(Localizations.Settings.token, text: $token)
                .textFieldStyle(.roundedBorder)
                .disabled(viewModel.state.isConnecting)
                .onSubmit(connect)

            HStack {
                Button(viewModel.state.isConnecting ? Localizations.Settings.connecting : Localizations.Action.connect, action: connect)
                    .buttonStyle(.borderedProminent)
                    .disabled(token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || viewModel.state.isConnecting)

                if viewModel.state.hasCredential {
                    Button(Localizations.Action.cancel) { edit(nil) }
                        .disabled(viewModel.state.isConnecting)
                }
            }

            if let url = URL(string: Constants.tokenURL) {
                Link(Localizations.Settings.createToken, destination: url)
                    .font(.caption)
            }
        }
    }

    private var notificationsSection: some View {
        VStack(alignment: .leading, spacing: Margin.x4) {
            Label(Localizations.Settings.Notifications.title, systemImage: "bell")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            Text(Localizations.Settings.Notifications.details)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            switch viewModel.notificationPermission {
            case .allowed:
                Label(Localizations.Settings.Notifications.allowed, systemImage: "checkmark.circle")
                    .font(.caption)
            case .denied:
                Text(Localizations.Settings.Notifications.denied)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .notDetermined:
                Button(Localizations.Settings.Notifications.allow) {
                    Task {
                        await viewModel.requestNotificationPermission()
                    }
                }
                .disabled(viewModel.isRequestingNotificationPermission)
            case nil:
                ProgressView()
                    .controlSize(.small)
            }

            if let error = viewModel.notificationPermissionError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Colors.warning.color)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Margin.x6)
        .background(Colors.cardBackground.color, in: RoundedRectangle(cornerRadius: Margin.x5))
    }

    private var startupSection: some View {
        VStack(alignment: .leading, spacing: Margin.x4) {
            Toggle(
                Localizations.Settings.launchAtLogin,
                isOn: Binding(get: { viewModel.launchesAtLogin }, set: viewModel.setLaunchesAtLogin)
            )
            .toggleStyle(.switch)

            if let error = viewModel.loginItemError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Colors.warning.color)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Margin.x6)
        .background(Colors.cardBackground.color, in: RoundedRectangle(cornerRadius: Margin.x5))
    }

    private func edit(_ editor: TokenEditor?, name: String = "") {
        viewModel.clearConnectionError()
        self.editor = editor
        self.name = name
        token = ""
    }

    private func connect() {
        let id: UUID?
        if case .replace(let connectionID) = editor {
            id = connectionID
        } else {
            id = nil
        }
        viewModel.connect(token: token, name: name, replacing: id)
        token = ""
    }

}

private enum TokenEditor: Equatable {
    case add
    case replace(UUID)
}

private enum Constants {
    static let tokenURL = "https://github.com/settings/personal-access-tokens/new"
}
