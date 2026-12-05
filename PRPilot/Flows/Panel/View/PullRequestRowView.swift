// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import SwiftUI

struct PullRequestRowView: View {

    // MARK: - Properties
    let pullRequest: PullRequest
    let isMergeEnabled: Bool
    let isMerging: Bool
    let merge: () -> Void

    // MARK: - Layout
    var body: some View {
        VStack(alignment: .leading, spacing: .zero) {
            requestLink
            if pullRequest.canMerge {
                Button(isMerging ? Localizations.Merge.progress : Localizations.Action.merge, action: merge)
                    .controlSize(.small)
                    .disabled(!isMergeEnabled)
                    .padding(.leading, Margin.x5 + Margin.x9 + Margin.x4)
                    .padding(.bottom, Margin.x4)
            }
        }
    }

    private var requestLink: some View {
        Link(destination: pullRequest.url) {
            HStack(alignment: .top, spacing: Margin.x4) {
                Image(systemName: pullRequest.status.symbolName)
                    .foregroundStyle(pullRequest.status.color)
                    .frame(width: Margin.x9)
                    .padding(.top, Margin.x1)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: Margin.x2) {
                    Text(pullRequest.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    HStack(spacing: Margin.x3) {
                        Text("#\(pullRequest.number)")
                            .monospacedDigit()
                        statusLabel
                        if pullRequest.isDraft {
                            Text(Localizations.Panel.draft)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Spacer(minLength: Margin.x2)
                Image(systemName: "arrow.up.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .padding(.top, Margin.x1)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, Margin.x4)
            .padding(.horizontal, Margin.x5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(pullRequest.title)
    }

    @ViewBuilder private var statusLabel: some View {
        if let date = pullRequest.statusSince {
            let time = Calendar.current.isDateInToday(date)
                ? date.formatted(date: .omitted, time: .shortened)
                : date.formatted(.dateTime.month(.abbreviated).day().hour().minute())
            Text(Localizations.Panel.statusWithTime(pullRequest.status.title, time))
                .monospacedDigit()
                .accessibilityLabel(Localizations.Panel.statusWithTime(
                    pullRequest.status.title,
                    date.formatted(date: .abbreviated, time: .shortened)
                ))
        } else {
            Text(pullRequest.status.title)
        }
    }

}
