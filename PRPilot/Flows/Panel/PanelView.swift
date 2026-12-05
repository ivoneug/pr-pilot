// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import SwiftUI

struct PanelView: View {

    // MARK: - Properties
    @ObservedObject var viewModel: PanelViewModel
    let isDetached: Bool
    @State private var mergeCandidate: PullRequest?

    // MARK: - Layout
    var body: some View {
        VStack(spacing: .zero) {
            header
            if let snapshot = viewModel.state.snapshot {
                PullRequestSummaryView(summary: snapshot.summary)
                    .padding(.horizontal, Margin.x7)
                    .padding(.bottom, Margin.x5)
            }
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            footer
        }
        .background(.regularMaterial)
        .alert(item: $mergeCandidate) { request in
            Alert(
                title: Text(Localizations.Merge.confirm(request.repository, String(request.number))),
                message: Text(request.title),
                primaryButton: .default(Text(Localizations.Action.merge)) { viewModel.merge(request) },
                secondaryButton: .cancel()
            )
        }
        .alert(Localizations.Merge.failed, isPresented: Binding(
            get: { viewModel.mergeError != nil },
            set: { isPresented in
                if !isPresented {
                    viewModel.mergeError = nil
                }
            }
        )) {
            Button(Localizations.Action.ok) {}
        } message: {
            Text(viewModel.mergeError ?? "")
        }
    }

    private var header: some View {
        HStack(spacing: Margin.x3) {
            Image(systemName: CommonConstants.appSymbol)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: Margin.x17, height: Margin.x17)
                .background(
                    Colors.accentColor.color.opacity(Constants.iconBackgroundOpacity),
                    in: RoundedRectangle(cornerRadius: Margin.x4)
                )
                .accessibilityHidden(true)
            Text(Localizations.Panel.title)
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            SymbolButton(
                symbolName: "arrow.clockwise",
                help: Localizations.Action.refresh,
                isEnabled: viewModel.state.hasCredential && !viewModel.state.isRefreshing,
                action: viewModel.refresh
            )
            SymbolButton(
                symbolName: isDetached ? "rectangle.portrait.and.arrow.right" : "macwindow",
                help: isDetached ? Localizations.Action.attach : Localizations.Action.detach,
                action: { viewModel.toggleWindow(isDetached: isDetached) }
            )
            SymbolButton(symbolName: "gearshape", help: Localizations.Menu.settings, action: viewModel.showSettings)
        }
        .padding(.horizontal, Margin.x7)
        .padding(.vertical, Margin.x6)
    }

    @ViewBuilder private var content: some View {
        if let snapshot = viewModel.state.snapshot, !snapshot.groups.isEmpty {
            requestList(snapshot.groups)
        } else if viewModel.state.isRefreshing {
            ProgressView(Localizations.Panel.loading)
        } else if let error = viewModel.state.refreshError ?? viewModel.state.connectionError {
            ContentUnavailableView {
                Label(Localizations.Panel.unavailable, systemImage: "exclamationmark.triangle")
            } description: {
                Text(error.message)
            } actions: {
                if !viewModel.state.hasCredential || error == .github(.unauthorized) {
                    Button(Localizations.Menu.settings, action: viewModel.showSettings)
                } else {
                    Button(Localizations.Action.refresh, action: viewModel.refresh)
                }
            }
        } else if viewModel.state.hasCredential {
            ContentUnavailableView(
                Localizations.Panel.empty,
                systemImage: "checkmark.circle",
                description: Text(Localizations.Panel.emptyDetails)
            )
        } else {
            ContentUnavailableView {
                Label(Localizations.Panel.connect, systemImage: CommonConstants.appSymbol)
            } description: {
                Text(Localizations.Panel.connectDetails)
            } actions: {
                Button(Localizations.Action.connect, action: viewModel.showSettings)
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private func requestList(_ groups: [PullRequestGroup]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Margin.x7) {
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: Margin.x3) {
                        HStack(spacing: Margin.x3) {
                            Image(systemName: "tray")
                                .accessibilityHidden(true)
                            Text(group.repository)
                                .lineLimit(1)
                                .accessibilityAddTraits(.isHeader)
                            Spacer()
                            Text(group.pullRequests.count.formatted())
                                .monospacedDigit()
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, Margin.x2)

                        VStack(spacing: .zero) {
                            ForEach(group.pullRequests) { pullRequest in
                                if pullRequest.id != group.pullRequests.first?.id {
                                    Divider()
                                        .padding(.horizontal, Margin.x5)
                                }
                                PullRequestRowView(
                                    pullRequest: pullRequest,
                                    isMergeEnabled: viewModel.canMerge(pullRequest),
                                    isMerging: viewModel.mergingID == pullRequest.id,
                                    merge: { mergeCandidate = pullRequest }
                                )
                            }
                        }
                        .background(Colors.cardBackground.color, in: RoundedRectangle(cornerRadius: Margin.x5))
                    }
                }
            }
            .padding(Margin.x7)
        }
    }

    private var footer: some View {
        HStack(spacing: Margin.x4) {
            if !viewModel.state.accountNames.isEmpty {
                Text(viewModel.state.accountNames)
                    .lineLimit(1)
            }
            Spacer(minLength: .zero)
            if let error = viewModel.state.refreshError, viewModel.state.snapshot != nil {
                Label(Localizations.Panel.stale, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Colors.warning.color)
                    .help(error.message)
                    .accessibilityLabel(error.message)
            } else if viewModel.state.isRefreshing {
                Text(Localizations.Panel.refreshing)
            } else if let snapshot = viewModel.state.snapshot {
                Text(Localizations.Panel.updated(snapshot.updatedAt.formatted(date: .omitted, time: .shortened)))
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(minHeight: Margin.x9)
        .padding(.horizontal, Margin.x7)
        .padding(.vertical, Margin.x3)
    }

}

private enum Constants {
    static let iconBackgroundOpacity = 0.13
}
