// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import AppKit

enum StatusIconRenderer {

    // MARK: - Nested types
    struct Icon {
        let template: NSImage
        let colors: NSImage?
    }

    private struct Segment {
        let image: NSImage?
        let text: NSAttributedString
        let usesColor: Bool

        var symbolWidth: CGFloat {
            guard let image else {
                return .zero
            }
            return image.size.width + Margin.x1
        }

        var width: CGFloat {
            symbolWidth + ceil(text.size().width)
        }
    }

    // MARK: - Internal methods
    static func icon(summary: PullRequestSummary?, hasError: Bool, appearance: NSAppearance) -> Icon {
        guard let summary else {
            return Icon(template: idleImage(hasError: hasError), colors: nil)
        }

        let segments = makeSegments(summary: summary, appearance: appearance)
        let warning = hasError ? symbol(Constants.errorSymbol, color: .black) : nil
        var width = segments.reduce(CGFloat.zero) { $0 + $1.width } + Margin.x4 * CGFloat(segments.count - 1)
        if let warning {
            width += Margin.x4 + warning.size.width
        }

        let size = NSSize(width: ceil(width), height: Constants.height)
        let template = NSImage(size: size, flipped: false) { rect in
            drawSummary(segments: segments, warning: warning, drawsColors: false, in: rect)
            return true
        }
        template.isTemplate = true

        let colors = NSImage(size: size, flipped: false) { rect in
            drawSummary(segments: segments, warning: nil, drawsColors: true, in: rect)
            return true
        }
        return Icon(template: template, colors: colors)
    }

    // MARK: - Private methods
    private static func idleImage(hasError: Bool) -> NSImage {
        let name = hasError ? Constants.errorSymbol : CommonConstants.appSymbol
        let glyph = symbol(name, color: .black)
        let size = NSSize(width: ceil(glyph?.size.width ?? Constants.height), height: Constants.height)
        let image = NSImage(size: size, flipped: false) { rect in
            if let glyph {
                draw(glyph, at: rect.minX, in: rect)
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func makeSegments(summary: PullRequestSummary, appearance: NSAppearance) -> [Segment] {
        var segments: [Segment] = []
        appearance.performAsCurrentDrawingAppearance {
            segments = PullRequestStatus.allCases.map { status in
                let color = status.accentColor?.nsColor.usingColorSpace(.sRGB)
                return Segment(
                    image: symbol(status.symbolName, color: color ?? .black),
                    text: NSAttributedString(string: summary.count(for: status).formatted(), attributes: Constants.numberAttributes),
                    usesColor: color != nil
                )
            }
        }
        return segments
    }

    private static func drawSummary(segments: [Segment], warning: NSImage?, drawsColors: Bool, in rect: NSRect) {
        var offset = rect.minX
        for segment in segments {
            if let image = segment.image, segment.usesColor == drawsColors {
                draw(image, at: offset, in: rect)
            }
            if !drawsColors {
                let textSize = segment.text.size()
                segment.text.draw(at: NSPoint(x: offset + segment.symbolWidth, y: floor(rect.midY - textSize.height / 2)))
            }
            offset += segment.width + Margin.x4
        }
        if let warning {
            draw(warning, at: offset, in: rect)
        }
    }

    private static func symbol(_ name: String, color: NSColor) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: Constants.symbolSize, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config)
    }

    private static func draw(_ symbol: NSImage, at offset: CGFloat, in rect: NSRect) {
        let origin = NSPoint(x: offset, y: floor(rect.midY - symbol.size.height / 2))
        symbol.draw(in: NSRect(origin: origin, size: symbol.size))
    }

}

private enum Constants {
    static let errorSymbol = "exclamationmark.triangle"
    static let symbolSize: CGFloat = 12
    static let height: CGFloat = 18
    static let numberAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
        .foregroundColor: NSColor.black
    ]
}
