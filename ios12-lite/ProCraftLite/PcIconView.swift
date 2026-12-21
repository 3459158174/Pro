import UIKit

/// Turns one of the app's path strings (`M x y L x y … Z`, the only commands its icons use) into a
/// `CGPath`, so the glyphs here are the same vectors rather than look-alikes.
enum PcIconPath {

    static func path(_ d: String) -> CGPath {
        let path = CGMutablePath()
        var current = CGPoint.zero
        var start = CGPoint.zero
        var i = d.startIndex
        while i < d.endIndex {
            let command = d[i]
            switch command {
            case "M", "m", "L", "l":
                i = d.index(after: i)
                let (x, afterX) = number(d, i)
                let (y, afterY) = number(d, afterX)
                i = afterY
                var point = CGPoint(x: x, y: y)
                if command == "m" || command == "l" {
                    point = CGPoint(x: current.x + x, y: current.y + y)
                }
                if command == "M" || command == "m" {
                    path.move(to: point)
                    start = point
                } else {
                    path.addLine(to: point)
                }
                current = point
            case "Z", "z":
                path.closeSubpath()
                current = start
                i = d.index(after: i)
            default:
                i = d.index(after: i)
            }
        }
        return path
    }

    private static func number(_ d: String, _ from: String.Index) -> (CGFloat, String.Index) {
        var i = from
        while i < d.endIndex, d[i] == " " || d[i] == "," { i = d.index(after: i) }
        var text = ""
        if i < d.endIndex, d[i] == "-" || d[i] == "+" {
            text.append(d[i])
            i = d.index(after: i)
        }
        while i < d.endIndex, d[i].isNumber || d[i] == "." {
            text.append(d[i])
            i = d.index(after: i)
        }
        return (CGFloat(Double(text) ?? 0), i)
    }
}

/// One of the app's icons, drawn in a tint at `size` across.
final class PcIconView: UIView {

    private let icon: PcIconData.Icon
    private let paths: [(CGPath, PcIconData.Part)]
    var tint: UIColor {
        didSet { setNeedsDisplay() }
    }

    init(icon: PcIconData.Icon, tint: UIColor) {
        self.icon = icon
        self.tint = tint
        self.paths = icon.parts.map { (PcIconPath.path($0.d), $0) }
        super.init(frame: .zero)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { return nil }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), !paths.isEmpty else { return }
        let scale = min(bounds.width / icon.width, bounds.height / icon.height)
        let w = icon.width * scale, h = icon.height * scale
        context.translateBy(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2)
        context.scaleBy(x: scale, y: scale)
        tint.setFill()
        tint.setStroke()
        for (path, part) in paths {
            if part.fill {
                context.addPath(path)
                context.fillPath(using: part.evenOdd ? .evenOdd : .winding)
            }
            if part.stroke > 0 {
                context.addPath(path)
                context.setLineWidth(part.stroke)
                context.setLineCap(.round)
                context.setLineJoin(.round)
                context.strokePath()
            }
        }
    }
}
