import AppKit

/// The app's glyph: a plain globe, drawn for this app. Used for the status bar
/// item, the popover header and the About panel.
///
/// Three strokes on a 24x24 box: the outline, the equator and one meridian. No
/// check mark, because the glyph names the app and the switches in the panel
/// already say which browser is the default.
///
/// The line weight is set to match the other glyphs in the menu bar. Finder's
/// and Terminal's frames measure 2.2 device pixels on a Retina display, which is
/// 1.1pt, so at 14pt the stroke is 1.1pt and it scales with the size. In box
/// units that is 24 * 1.1 / 14.
///
/// Main-actor isolated for the cache below. Every caller is a view or the app
/// delegate, so this costs nothing and is what lets the target build in Swift 6
/// language mode: a plain `static var` is shared mutable state there, and the
/// alternative, a lock around a cache only the main thread ever reaches, would
/// be ceremony around a race that cannot happen.
///
/// Drawn rather than an SF Symbol: this is the app's own mark, in the menu bar and the
/// panel header, and it has to read as this app at a glance (brandbook 8.1). The nearest
/// symbol, `globe`, would make it look like a network or language setting (D-88, Goran 2026-12-21).
@MainActor
enum GlobeIcon {
    private static let boxSize: CGFloat = 24
    private static let referenceSize: CGFloat = 14
    private static let referenceStrokePoints: CGFloat = 1.1

    /// Stroke width in box units, so the line is `referenceStrokePoints` at `referenceSize`.
    private static let strokeWidth: CGFloat = boxSize * referenceStrokePoints / referenceSize

    /// The meridian is an ellipse 9 wide and 20 tall, drawn as four cubic curves
    /// (control offset 0.5523 of each radius).
    private static let elements: [SVGRenderer.Element] = [
        SVGRenderer.Element(kind: .circle(cx: 12, cy: 12, r: 10)),
        SVGRenderer.Element(kind: .line(x1: 2, y1: 12, x2: 22, y2: 12)),
        SVGRenderer.Element(
            kind: .path(
                "M12 2C14.485 2 16.5 6.477 16.5 12C16.5 17.523 14.485 22 12 22"
                    + "C9.515 22 7.5 17.523 7.5 12C7.5 6.477 9.515 2 12 2Z"
            )
        ),
    ]

    private static var cache: [CGFloat: NSImage] = [:]

    /// Template image for the status bar. Brand book §8.1 asks for a template image;
    /// Imperator AirDrop sets its status bar glyph to 14x14pt, and this matches it.
    static func statusBarImage(size: CGFloat = 14) -> NSImage {
        if let cached = cache[size] { return cached }
        let image = SVGRenderer.render(elements: elements, size: size, strokeWidth: strokeWidth)
        image.isTemplate = true
        cache[size] = image
        return image
    }
}
