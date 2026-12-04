// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

@testable import PRPilot

import AppKit
import XCTest

final class StatusIconRendererTests: XCTestCase {

    func testSignedOutAndErrorIconsUseSystemTemplateTint() throws {
        let appearance = try XCTUnwrap(NSAppearance(named: .darkAqua))
        let idle = StatusIconRenderer.icon(summary: nil, hasError: false, appearance: appearance)
        let error = StatusIconRenderer.icon(summary: nil, hasError: true, appearance: appearance)

        XCTAssertTrue(idle.template.isTemplate)
        XCTAssertTrue(error.template.isTemplate)
        XCTAssertNil(idle.colors)
        XCTAssertNil(error.colors)
        XCTAssertFalse(try visibleColors(in: idle.template).isEmpty)
        XCTAssertFalse(try visibleColors(in: error.template).isEmpty)
    }

    func testSummaryContainsColoredReviewIconsEvenWithZeroCountsInBothAppearances() throws {
        for status in PullRequestStatus.allCases {
            XCTAssertNotNil(NSImage(systemSymbolName: status.symbolName, accessibilityDescription: nil), status.symbolName)
        }

        let summary = PullRequestSummary(pullRequests: [])
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let appearance = try XCTUnwrap(NSAppearance(named: name))
            let idle = StatusIconRenderer.icon(summary: nil, hasError: false, appearance: appearance)
            let counters = StatusIconRenderer.icon(summary: summary, hasError: false, appearance: appearance)
            let stale = StatusIconRenderer.icon(summary: summary, hasError: true, appearance: appearance)
            let coloredIcons = try XCTUnwrap(counters.colors)

            XCTAssertTrue(counters.template.isTemplate)
            XCTAssertFalse(coloredIcons.isTemplate)
            XCTAssertEqual(counters.template.size, coloredIcons.size)
            XCTAssertGreaterThan(counters.template.size.width, idle.template.size.width)
            XCTAssertGreaterThan(stale.template.size.width, counters.template.size.width)

            let pixels = try visibleColors(in: coloredIcons)
            XCTAssertTrue(pixels.contains { $0.redComponent > $0.greenComponent + 0.5 && $0.redComponent > $0.blueComponent + 0.5 })
            XCTAssertTrue(pixels.contains { $0.greenComponent > $0.redComponent + 0.2 && $0.greenComponent > $0.blueComponent + 0.2 })
        }
    }

    private func visibleColors(in image: NSImage) throws -> [NSColor] {
        let data = try XCTUnwrap(image.tiffRepresentation)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: data))
        var result: [NSColor] = []
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                if let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), color.alphaComponent > 0.9 {
                    result.append(color)
                }
            }
        }
        return result
    }

}
