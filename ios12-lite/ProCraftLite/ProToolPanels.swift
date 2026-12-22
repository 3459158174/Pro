import UIKit
import CoreGraphics

/// A floating panel the tools use, drawn like the iPad app's panels: dark, 35 corners, a title across
/// the top and a scroll of controls under it. Everything is UIKit so it runs on iOS 12.
final class OverlayPanel: UIView {

    private enum Ink {
        static let panel = UIColor(red: 0x1E / 255, green: 0x1E / 255, blue: 0x1E / 255, alpha: 0.97)
        static let title = UIColor(red: 0xC7 / 255, green: 0xC7 / 255, blue: 0xC7 / 255, alpha: 1)
        static let text = UIColor(white: 0.88, alpha: 1)
        static let dim = UIColor(white: 0.58, alpha: 1)
        static let button = UIColor(red: 0x30 / 255, green: 0x30 / 255, blue: 0x30 / 255, alpha: 1)
        static let accent = UIColor(red: 0, green: 0x76 / 255, blue: 0xFD / 255, alpha: 1)
    }

    private let header = UILabel(frame: .zero)
    private let close = UIButton(type: .custom)
    private let scroll = UIScrollView(frame: .zero)
    private let stack = UIStackView(frame: .zero)

    var onClose: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Ink.panel
        layer.cornerRadius = 28
        if #available(iOS 13.0, *) {
            layer.cornerCurve = .continuous
        }
        layer.masksToBounds = true
        layer.borderWidth = 1
        layer.borderColor = UIColor(white: 1, alpha: 0.07).cgColor

        header.textColor = Ink.title
        header.font = .systemFont(ofSize: 21, weight: .bold)
        header.lineBreakMode = .byTruncatingTail
        addSubview(header)

        close.setTitle("✕", for: .normal)
        close.setTitleColor(Ink.title, for: .normal)
        close.titleLabel?.font = .systemFont(ofSize: 19, weight: .medium)
        close.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        addSubview(close)

        scroll.alwaysBounceVertical = true
        scroll.showsVerticalScrollIndicator = false
        addSubview(scroll)

        stack.axis = .vertical
        stack.spacing = 10
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -18),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16),
        ])
    }

    required init?(coder: NSCoder) { return nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        header.frame = CGRect(x: 22, y: 14, width: w - 78, height: 30)
        close.frame = CGRect(x: w - 54, y: 10, width: 44, height: 38)
        scroll.frame = CGRect(x: 0, y: 54, width: w, height: max(0, bounds.height - 54))
    }

    @objc private func closeTapped() { onClose?() }

    /// Empties the panel and sets its title.
    func reset(title: String) {
        header.text = title
        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        scroll.setContentOffset(.zero, animated: false)
    }

    // MARK: - Content helpers

    @discardableResult
    func addLabel(_ text: String, size: CGFloat = 13, colour: UIColor? = nil) -> UILabel {
        let label = UILabel(frame: .zero)
        label.numberOfLines = 0
        label.text = text
        label.textColor = colour ?? Ink.dim
        label.font = .systemFont(ofSize: size)
        stack.addArrangedSubview(label)
        return label
    }

    @discardableResult
    func addButton(_ title: String, accent: Bool = false, onTap: @escaping () -> Void) -> UIButton {
        let button = PanelActionButton(frame: .zero)
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        button.titleLabel?.lineBreakMode = .byTruncatingTail
        button.backgroundColor = accent ? Ink.accent : Ink.button
        button.layer.cornerRadius = 11
        button.onTap = onTap
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        stack.addArrangedSubview(button)
        return button
    }

    /// A two-column grid of buttons.
    func addButtons(_ items: [(String, () -> Void)], columns: Int = 2) {
        let cols = max(1, columns)
        var index = 0
        while index < items.count {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = 8
            row.distribution = .fillEqually
            row.alignment = .fill
            for _ in 0..<cols {
                if index < items.count {
                    let item = items[index]
                    let button = PanelActionButton(frame: .zero)
                    button.setTitle(item.0, for: .normal)
                    button.setTitleColor(.white, for: .normal)
                    button.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
                    button.titleLabel?.lineBreakMode = .byTruncatingTail
                    button.backgroundColor = Ink.button
                    button.layer.cornerRadius = 11
                    button.onTap = item.1
                    button.heightAnchor.constraint(equalToConstant: 42).isActive = true
                    row.addArrangedSubview(button)
                } else {
                    let spacer = UIView(frame: .zero)
                    row.addArrangedSubview(spacer)
                }
                index += 1
            }
            stack.addArrangedSubview(row)
        }
    }

    @discardableResult
    func addSlider(_ title: String, value: Float, range: ClosedRange<Float>,
                   onChange: @escaping (Float) -> Void) -> PanelSlider {
        let slider = PanelSlider(frame: .zero)
        slider.title = title
        slider.range = range
        slider.value = min(max(value, range.lowerBound), range.upperBound)
        slider.onChange = onChange
        slider.heightAnchor.constraint(equalToConstant: 60).isActive = true
        stack.addArrangedSubview(slider)
        return slider
    }

    func addSwitch(_ title: String, on: Bool, onChange: @escaping (Bool) -> Void) {
        let row = PanelSwitchRow(frame: .zero)
        row.title = title
        row.isOn = on
        row.onChange = onChange
        row.heightAnchor.constraint(equalToConstant: 40).isActive = true
        stack.addArrangedSubview(row)
    }

    @discardableResult
    func addSegment(_ options: [String], selected: Int, onChange: @escaping (Int) -> Void) -> PanelSegment {
        let control = PanelSegment(options: options)
        control.selectedSegmentIndex = selected
        control.backgroundColor = Ink.button
        control.tintColor = Ink.accent
        if #available(iOS 13.0, *) {
            control.selectedSegmentTintColor = Ink.accent
        }
        control.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        control.setTitleTextAttributes([.foregroundColor: UIColor(white: 0.85, alpha: 1)], for: .normal)
        control.onChange = onChange
        control.heightAnchor.constraint(equalToConstant: 36).isActive = true
        stack.addArrangedSubview(control)
        return control
    }

    func addCustom(_ view: UIView, height: CGFloat) {
        view.heightAnchor.constraint(equalToConstant: height).isActive = true
        stack.addArrangedSubview(view)
    }

    func addSpacer(_ height: CGFloat = 6) {
        let view = UIView(frame: .zero)
        view.heightAnchor.constraint(equalToConstant: height).isActive = true
        stack.addArrangedSubview(view)
    }
}

/// A segmented control that reports its chosen index through a closure.
final class PanelSegment: UISegmentedControl {
    var onChange: ((Int) -> Void)?

    convenience init(options: [String]) {
        self.init(frame: .zero)
        for (i, title) in options.enumerated() {
            insertSegment(withTitle: title, at: i, animated: false)
        }
        selectedSegmentIndex = 0
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        addTarget(self, action: #selector(changed), for: .valueChanged)
    }

    required init?(coder: NSCoder) { return nil }

    @objc private func changed() { onChange?(selectedSegmentIndex) }
}

/// A button that calls a closure rather than a selector.
final class PanelActionButton: UIButton {
    var onTap: (() -> Void)?
    override init(frame: CGRect) {
        super.init(frame: frame)
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }
    required init?(coder: NSCoder) { return nil }
    @objc private func tapped() { onTap?() }
}

/// A labelled horizontal slider: title, value at the right, a thin track and a knob, touched anywhere.
final class PanelSlider: UIControl {

    var title: String = "" { didSet { titleLabel.text = title } }
    var range: ClosedRange<Float> = 0...1 { didSet { setNeedsLayout() } }
    var value: Float = 0 {
        didSet {
            value = min(max(value, range.lowerBound), range.upperBound)
            update()
        }
    }
    var onChange: ((Float) -> Void)?
    var onEnd: ((Float) -> Void)?

    private let titleLabel = UILabel(frame: .zero)
    private let valueLabel = UILabel(frame: .zero)
    private let track = UIView(frame: .zero)
    private let fill = UIView(frame: .zero)
    private let knob = UIView(frame: .zero)
    private var lastCalled: Float?

    override init(frame: CGRect) {
        super.init(frame: frame)
        titleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        titleLabel.textColor = UIColor(white: 0.88, alpha: 1)
        addSubview(titleLabel)
        valueLabel.font = .systemFont(ofSize: 12)
        valueLabel.textColor = UIColor(white: 0.58, alpha: 1)
        valueLabel.textAlignment = .right
        addSubview(valueLabel)
        track.backgroundColor = UIColor(white: 0.27, alpha: 1)
        track.layer.cornerRadius = 2
        addSubview(track)
        fill.backgroundColor = UIColor(red: 0, green: 0x76 / 255, blue: 0xFD / 255, alpha: 1)
        fill.layer.cornerRadius = 2
        addSubview(fill)
        knob.backgroundColor = UIColor(white: 0.95, alpha: 1)
        knob.layer.cornerRadius = 9
        addSubview(knob)
    }

    required init?(coder: NSCoder) { return nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        titleLabel.frame = CGRect(x: 0, y: 2, width: w - 64, height: 18)
        valueLabel.frame = CGRect(x: w - 64, y: 2, width: 64, height: 18)
        let trackY: CGFloat = 34
        track.frame = CGRect(x: 0, y: trackY, width: w, height: 4)
        let ratio = fraction()
        fill.frame = CGRect(x: 0, y: trackY, width: w * ratio, height: 4)
        knob.frame = CGRect(x: min(max(w * ratio - 9, -9), w - 9), y: trackY - 7, width: 18, height: 18)
    }

    private func fraction() -> CGFloat {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return CGFloat((value - range.lowerBound) / span)
    }

    private func update() {
        let span = range.upperBound - range.lowerBound
        if span >= 1.5 {
            valueLabel.text = String(format: "%.1f", value)
        } else {
            valueLabel.text = "\(Int((value * 100).rounded()))%"
        }
        setNeedsLayout()
    }

    private func update(from touch: UITouch) {
        let x = touch.location(in: self).x
        let ratio = min(max(x / max(bounds.width, 1), 0), 1)
        let next = range.lowerBound + Float(ratio) * (range.upperBound - range.lowerBound)
        value = next
        if lastCalled == nil || abs((lastCalled ?? -99) - next) > 0.0001 {
            lastCalled = next
            onChange?(next)
        }
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        update(from: touch)
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        update(from: touch)
        return true
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        lastCalled = nil
        onEnd?(value)
    }
}

/// A titled switch row.
final class PanelSwitchRow: UIView {
    var title: String = "" { didSet { label.text = title } }
    var isOn: Bool = false { didSet { toggle.isOn = isOn; refresh() } }
    var onChange: ((Bool) -> Void)?

    private let label = UILabel(frame: .zero)
    private let toggle = UISwitch(frame: .zero)

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: 14)
        label.textColor = UIColor(white: 0.88, alpha: 1)
        addSubview(label)
        toggle.addTarget(self, action: #selector(changed), for: .valueChanged)
        addSubview(toggle)
    }

    required init?(coder: NSCoder) { return nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = CGRect(x: 0, y: 0, width: bounds.width - 70, height: bounds.height)
        toggle.frame = CGRect(x: bounds.width - 51, y: (bounds.height - 31) / 2, width: 51, height: 31)
    }

    private func refresh() { toggle.isOn = isOn }
    @objc private func changed() {
        isOn = toggle.isOn
        onChange?(isOn)
    }
}

/// A UIKit ruler of buttons for a selection or mode shown at the bottom of the canvas.
final class FloatingBar: UIView {
    private let stack = UIStackView(frame: .zero)
    var onTap: ((Int) -> Void)?
    private var buttons: [UIButton] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1C / 255, alpha: 0.93)
        layer.cornerRadius = 21
        layer.borderWidth = 1
        layer.borderColor = UIColor(white: 1, alpha: 0.09).cgColor
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.spacing = 2
        stack.frame = bounds
        stack.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(stack)
    }

    required init?(coder: NSCoder) { return nil }

    func configure(_ titles: [String], selected: [Int] = []) {
        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        buttons = []
        for (i, title) in titles.enumerated() {
            let button = UIButton(type: .custom)
            button.tag = i
            button.setTitle(title, for: .normal)
            button.setTitleColor(selected.contains(i) ? UIColor(red: 0, green: 0x76 / 255, blue: 0xFD / 255, alpha: 1)
                                                      : UIColor(white: 0.85, alpha: 1), for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
            button.addTarget(self, action: #selector(tapped(_:)), for: .touchUpInside)
            stack.addArrangedSubview(button)
            buttons.append(button)
        }
    }

    @objc private func tapped(_ sender: UIButton) { onTap?(sender.tag) }
}

// MARK: - Images

extension PcImage {
    /// Straight RGBA8 (not premultiplied), the form `CanvasSession.insertImage` and `paste` take,
    /// at most `maxSide` on its longer edge. Also turns the photo upright as its orientation says.
    static func straight(from image: UIImage, maxSide: CGFloat = 4096) -> ThumbnailImage? {
        var size = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        guard size.width > 0, size.height > 0 else { return nil }
        let longest = max(size.width, size.height)
        if longest > maxSide {
            let ratio = maxSide / longest
            size = CGSize(width: max(1, (size.width * ratio).rounded()),
                          height: max(1, (size.height * ratio).rounded()))
        }
        let w = max(1, Int(size.width.rounded())), h = max(1, Int(size.height.rounded()))
        UIGraphicsBeginImageContextWithOptions(CGSize(width: CGFloat(w), height: CGFloat(h)), false, 1)
        image.draw(in: CGRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h)))
        let drawn = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        guard let cg = drawn?.cgImage else { return nil }
        var buffer = [UInt8](repeating: 0, count: w * h * 4)
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: &buffer, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(cg, in: CGRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h)))
        // premultiplied RGBA -> straight RGBA
        var i = 0
        while i < buffer.count {
            let a = Int(buffer[i + 3])
            if a > 0 && a < 255 {
                buffer[i] = UInt8(min(255, Int(buffer[i]) * 255 / a))
                buffer[i + 1] = UInt8(min(255, Int(buffer[i + 1]) * 255 / a))
                buffer[i + 2] = UInt8(min(255, Int(buffer[i + 2]) * 255 / a))
            }
            i += 4
        }
        return ThumbnailImage(width: UInt32(w), height: UInt32(h), rgba: Data(buffer))
    }

    static func ui(from thumb: ThumbnailImage) -> UIImage? {
        return PcImage.rgba(thumb.rgba, width: thumb.width, height: thumb.height)
    }
}

/// Shares files with the system sheet; on iPad it hangs from `source`.
enum PcShare {
    static func present(_ urls: [URL], from host: UIViewController, source: UIView?) {
        guard !urls.isEmpty else { return }
        let controller = UIActivityViewController(activityItems: urls, applicationActivities: nil)
        if let pop = controller.popoverPresentationController {
            let anchor = source ?? host.view!
            pop.sourceView = anchor
            pop.sourceRect = anchor.bounds
            pop.permittedArrowDirections = []
        }
        host.present(controller, animated: true, completion: nil)
    }
}
