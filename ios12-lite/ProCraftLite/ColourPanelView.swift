import UIKit
import CoreGraphics

/// The colour panel: the app's colour disc as the iPad app draws it (ios/ProCraft/ColorPanel.swift:
/// `discRadius` 105, the ring 124 to 182, 364 across): the hue ring around a saturation and
/// brightness disc the core draws (`discPicture`). Touching the ring picks the hue; touching the
/// disc picks saturation and brightness through the core's mapping (`discToSquarePoint`).
final class ColourPanelView: UIView {

    static let panelWidth: CGFloat = 376
    static let panelHeight: CGFloat = 452

    private enum Metric {
        static let header: CGFloat = 64
        static let left: CGFloat = 6
        static let top: CGFloat = 8
        static let across: CGFloat = 364
        static let discRadius: CGFloat = 105
        static let ringInner: CGFloat = 124
        static let ringOuter: CGFloat = 182
    }

    private enum Ink {
        static let panel = UIColor(red: 0x1E / 255, green: 0x1E / 255, blue: 0x1E / 255, alpha: 0.97)
        static let title = UIColor(red: 0xC7 / 255, green: 0xC7 / 255, blue: 0xC7 / 255, alpha: 1)
    }

    private let titleLabel = UILabel(frame: .zero)

    private(set) var hue: Float = 0.6
    private(set) var saturation: Float = 0.8
    private(set) var brightness: Float = 0.9

    /// Called as the colour changes: red, green and blue, 0..1 (the session's `setColor`).
    var onChange: ((Float, Float, Float) -> Void)?

    private var discImage: UIImage?
    private var discHue: Float = -1
    private var discAsked: Float = -1
    private var discSide: Int = 0
    private var onRing: Bool?

    private let discRadius = Metric.discRadius

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Ink.panel
        layer.cornerRadius = 35
        if #available(iOS 13.0, *) {
            layer.cornerCurve = .continuous
        }
        layer.masksToBounds = true
        isMultipleTouchEnabled = false

        titleLabel.text = "Color"
        titleLabel.textColor = Ink.title
        titleLabel.font = .systemFont(ofSize: 24, weight: .bold)
        addSubview(titleLabel)
        discSide = max(1, Int((Metric.discRadius * 2 * UIScreen.main.scale).rounded()))
    }

    required init?(coder: NSCoder) { return nil }

    override var intrinsicContentSize: CGSize {
        return CGSize(width: ColourPanelView.panelWidth, height: ColourPanelView.panelHeight)
    }

    /// The disc's centre in this view's points.
    private var centre: CGPoint {
        return CGPoint(x: Metric.left + Metric.across / 2, y: Metric.header + Metric.top + Metric.across / 2)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        titleLabel.frame = CGRect(x: 24, y: 19, width: bounds.width - 48, height: 30)
        if discImage == nil {
            refreshDisc()
        }
    }

    // MARK: - Colour

    /// Sets the colour from the session's (red, green, blue in 0..1), keeping its hue, saturation
    /// and brightness, and redraws the disc for it.
    func setRGB(_ values: [Float]) {
        guard values.count >= 3 else { return }
        let r = UInt32(max(0, min(1, values[0])) * 255 + 0.5)
        let g = UInt32(max(0, min(1, values[1])) * 255 + 0.5)
        let b = UInt32(max(0, min(1, values[2])) * 255 + 0.5)
        let rgb = r << 16 | g << 8 | b
        let hsv = rgbToP3Hsv(rgb: rgb, p3: false)
        if hsv.count >= 3 {
            hue = hsv[0]
            saturation = hsv[1]
            brightness = hsv[2]
        }
        refreshDisc()
        setNeedsDisplay()
    }

    private func rgbOfCurrent() -> UInt32 {
        return p3HsvToRgb(h: hue, s: saturation, v: brightness, p3: false)
    }

    private func uiColor(_ rgb: UInt32) -> UIColor {
        return UIColor(red: CGFloat((rgb >> 16) & 0xFF) / 255,
                       green: CGFloat((rgb >> 8) & 0xFF) / 255,
                       blue: CGFloat(rgb & 0xFF) / 255,
                       alpha: 1)
    }

    private func notifyChange() {
        let rgb = rgbOfCurrent()
        onChange?(Float((rgb >> 16) & 0xFF) / 255, Float((rgb >> 8) & 0xFF) / 255, Float(rgb & 0xFF) / 255)
        setNeedsDisplay()
    }

    private func refreshDisc() {
        guard discHue != hue, discAsked != hue else { return }
        discAsked = hue
        let wanted = hue
        let side = max(1, discSide)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let data = discPicture(hue: wanted, side: UInt32(side))
            let image = PcImage.rgba(data, width: UInt32(side), height: UInt32(side))
            DispatchQueue.main.async {
                guard let self = self, let image = image, self.hue == wanted else { return }
                self.discImage = image
                self.discHue = wanted
                self.discAsked = wanted
                self.setNeedsDisplay()
            }
        }
    }

    // MARK: - Drawing

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let o = centre
        let mid = (Metric.ringInner + Metric.ringOuter) / 2

        // the hue ring, the grey track the knob sits on
        let ring = UIBezierPath(arcCenter: o, radius: mid, startAngle: 0, endAngle: .pi * 2, clockwise: true)
        ring.lineWidth = Metric.ringOuter - Metric.ringInner
        UIColor(white: 1, alpha: 0.14).setStroke()
        ring.stroke()

        // the saturation and brightness disc, drawn for the hue
        if let disc = discImage {
            disc.draw(in: CGRect(x: o.x - discRadius, y: o.y - discRadius,
                                 width: discRadius * 2, height: discRadius * 2))
        }

        // the ring's knob where the hue is, on the middle of the ring
        let turn = CGFloat(hue) * 2 * .pi
        let ringAt = CGPoint(x: o.x + cos(turn) * mid, y: o.y - sin(turn) * mid)
        drawKnob(context, at: ringAt, radius: 24, fill: uiColor(p3HsvToRgb(h: hue, s: 1, v: 1, p3: false)))

        // the disc's knob where saturation and brightness are
        let p = squareToDiscPoint(x: saturation * 2 - 1, y: 1 - brightness * 2)
        if p.count >= 2 {
            let at = CGPoint(x: o.x + CGFloat(p[0]) * discRadius, y: o.y + CGFloat(p[1]) * discRadius)
            drawKnob(context, at: at, radius: 10.75, fill: uiColor(rgbOfCurrent()))
        }
    }

    private func drawKnob(_ context: CGContext, at c: CGPoint, radius r: CGFloat, fill: UIColor) {
        let rect = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: 2), blur: 4, color: UIColor(white: 0, alpha: 0.35).cgColor)
        context.setFillColor(fill.cgColor)
        context.fillEllipse(in: rect)
        context.restoreGState()
        let ringRect = rect.insetBy(dx: 0.6, dy: 0.6)
        context.setStrokeColor(UIColor.white.cgColor)
        context.setLineWidth(1.2)
        context.strokeEllipse(in: ringRect)
    }

    // MARK: - Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let p = touch.location(in: self)
        let d = CGPoint(x: p.x - centre.x, y: p.y - centre.y)
        onRing = hypot(d.x, d.y) > max((Metric.discRadius + Metric.ringInner) / 2, discRadius)
        pick(touch)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        pick(touch)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        onRing = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        onRing = nil
    }

    private func pick(_ touch: UITouch) {
        let p = touch.location(in: self)
        let d = CGPoint(x: p.x - centre.x, y: p.y - centre.y)
        if onRing == true {
            var turn = Float(atan2(-d.y, d.x) / (2 * .pi))
            turn = (turn + 1).truncatingRemainder(dividingBy: 1)
            hue = turn
            refreshDisc()
        } else {
            var u = Float(d.x / discRadius)
            var v = Float(d.y / discRadius)
            let length = (u * u + v * v).squareRoot()
            if length > 1 {
                u /= length
                v /= length
            }
            let sq = discToSquarePoint(u: u, v: v)
            if sq.count >= 2 {
                saturation = max(0, min(1, (sq[0] + 1) / 2))
                brightness = max(0, min(1, (1 - sq[1]) / 2))
            }
        }
        notifyChange()
    }
}
