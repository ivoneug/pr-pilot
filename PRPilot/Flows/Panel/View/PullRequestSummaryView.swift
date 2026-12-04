// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import SwiftUI

struct PullRequestSummaryView: View {

    // MARK: - Properties
    let summary: PullRequestSummary

    // MARK: - Layout
    var body: some View {
        HStack(spacing: Margin.x4) {
            ForEach(PullRequestStatus.allCases) { status in
                VStack(alignment: .leading, spacing: Margin.x2) {
                    HStack(spacing: Margin.x3) {
                        Image(systemName: status.symbolName)
                            .foregroundStyle(status.color)
                        Text(summary.count(for: status).formatted())
                            .font(.system(.title2, design: .rounded, weight: .semibold).monospacedDigit())
                    }
                    Text(status.title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(Constants.labelScale)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Margin.x5)
                .background(Colors.cardBackground.color, in: RoundedRectangle(cornerRadius: Margin.x5))
                .accessibilityElement(children: .combine)
            }
        }
    }

}

private enum Constants {
    static let labelScale: CGFloat = 0.75
}
