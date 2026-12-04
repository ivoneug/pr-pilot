// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import SwiftUI

struct UpdatesSettingsView: View {

    // MARK: - Properties
    @ObservedObject var viewModel: SettingsViewModel

    // MARK: - Computed properties
    private var detail: String {
        switch viewModel.updates.activity {
        case .checking:
            return Localizations.Updates.checking
        case .downloading:
            return Localizations.Updates.downloading
        case .idle:
            break
        }
        switch viewModel.updates.availability {
        case .noRelease:
            return Localizations.Updates.noRelease
        case .upToDate:
            return Localizations.Updates.upToDate
        case .missingPackage(let version):
            return Localizations.Updates.missingPackage(version.description)
        case .available(let update):
            return Localizations.Updates.available(update.version.description)
        case nil:
            return Localizations.Updates.automatic
        }
    }

    // MARK: - Layout
    var body: some View {
        VStack(alignment: .leading, spacing: Margin.x4) {
            HStack {
                Label(Localizations.Updates.title, systemImage: "arrow.down.app")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if let version = viewModel.installedVersion {
                    Text(Localizations.Updates.installed(version.description))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if let error = viewModel.updates.error {
                Label(error.message, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(Colors.warning.color)
            }

            HStack(spacing: Margin.x4) {
                Button(Localizations.Updates.check, action: viewModel.checkForUpdates)
                if case .available = viewModel.updates.availability {
                    Button(Localizations.Updates.install, action: viewModel.installUpdate)
                        .buttonStyle(.borderedProminent)
                }
                if viewModel.updates.activity != .idle {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .disabled(viewModel.updates.activity != .idle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Margin.x6)
        .background(Colors.cardBackground.color, in: RoundedRectangle(cornerRadius: Margin.x5))
    }

}

private extension AppUpdateError {

    var message: String {
        switch self {
        case .invalidRelease:
            return Localizations.Updates.Error.invalidRelease
        case .releaseUnavailable:
            return Localizations.Updates.Error.releaseUnavailable
        case .downloadFailed:
            return Localizations.Updates.Error.downloadFailed
        case .invalidPackage:
            return Localizations.Updates.Error.invalidPackage
        case .installerUnavailable:
            return Localizations.Updates.Error.installerUnavailable
        }
    }

}
