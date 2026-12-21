import UIKit

/// The painting side bar, at the left as the app has it: 51 × 519 points, rounded 20 on its right
/// corners, a track each for the brush's size and its opacity, undo and redo at its foot.
/// (ios/ProCraft/Chrome.swift: `SideBar`, and its numbers from `Pc`.)
final class SideBarView: UIView {

    static let width: CGFloat = 51
    static let height: CGFloat = 519
    static let corner: CGFloat = 20

    var onSizeChange: ((CGFloat) -> Void)?
    var onOpacityChange: ((CGFloat) -> Void)?
    var onUndo: (() -> Void)?
    var onRedo: (() -> Void)?

    var size: CGFloat = 0.25 { didSet { setNeedsLayout() } }
    var opacity: CGFloat = 1 { didSet { setNeedsLayout() } }

    private let sizeSlider = SideSlider(frame: .zero)
    private let opacitySlider = SideSlider(frame: .zero)
    private let undoButton = UIButton(type: .custom)
    private let redoButton = UIButton(type: .custom)
    private let glass = UIVisualEffectView(effect: UIBlurEffect(style: .dark))

    private let trackTop: CGFloat = 6
    private let secondTrackTop: CGFloat = 248

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear

        // the frost the app draws its bars on: #171717 at 90% over the blur
        glass.frame = bounds
        glass.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        glass.layer.cornerRadius = SideBarView.corner
        glass.layer.maskedCorners = [.layerMaxXMinYCorner, .layerMaxXMaxYCorner]
        if #available(iOS 13.0, *) {
            glass.layer.cornerCurve = .continuous
        }
        glass.clipsToBounds = true
        addSubview(glass)
        let tint = UIView(frame: .zero)
        tint.backgroundColor = UIColor(red: 0.09, green: 0.09, blue: 0.09, alpha: 0.9)
        tint.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        glass.contentView.addSubview(tint)

        sizeSlider.onChange = { [weak self] value in
            self?.size = value
            self?.onSizeChange?(value)
        }
        opacitySlider.onChange = { [weak self] value in
            self?.opacity = value
            self?.onOpacityChange?(value)
        }
        addSubview(sizeSlider)
        addSubview(opacitySlider)

        for (button, icon, action) in [(undoButton, PcIconData.undo, #selector(undoTapped)),
                                       (redoButton, PcIconData.redo, #selector(redoTapped))] {
            let glyph = PcIconView(icon: icon, tint: UIColor(white: 0.78, alpha: 1))
            glyph.frame = CGRect(x: 6, y: 6, width: 22, height: 22)
            button.addSubview(glyph)
            button.addTarget(self, action: action, for: .touchUpInside)
            addSubview(button)
        }
    }

    required init?(coder: NSCoder) { return nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        glass.frame = bounds
        let trackHeight = secondTrackTop - trackTop - 2
        sizeSlider.frame = CGRect(x: 5, y: trackTop, width: bounds.width - 10, height: trackHeight)
        sizeSlider.value = size
        opacitySlider.frame = CGRect(x: 5, y: secondTrackTop, width: bounds.width - 10,
                                     height: bounds.height - secondTrackTop - 62)
        opacitySlider.value = opacity
        let foot = bounds.height - 56
        undoButton.frame = CGRect(x: (bounds.width - 34) / 2, y: foot, width: 34, height: 26)
        redoButton.frame = CGRect(x: (bounds.width - 34) / 2, y: foot + 28, width: 34, height: 26)
    }

    @objc private func undoTapped() { onUndo?() }
    @objc private func redoTapped() { onRedo?() }
}

/// One vertical track with its knob: drag anywhere on it to set the value, 0 at the top.
final class SideSlider: UIControl {

    var value: CGFloat = 0.5 { didSet { setNeedsLayout() } }
    var onChange: ((CGFloat) -> Void)?

    private let track = UIView(frame: .zero)
    private let knob = UIView(frame: .zero)

    override init(frame: CGRect) {
        super.init(frame: frame)
        track.backgroundColor = UIColor(white: 0.255, alpha: 1)   // Pc.slideTrack, dark
        track.layer.cornerRadius = 1.5
        setUpKnob()
    }

    required init?(coder: NSCoder) { return nil }

    private func setUpKnob() {
        knob.backgroundColor = UIColor(white: 0.93, alpha: 1)      // Pc.slideValue, dark
        knob.layer.cornerRadius = 7
        addSubview(track)
        addSubview(knob)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        track.frame = CGRect(x: (bounds.width - 3) / 2, y: 0, width: 3, height: bounds.height)
        let y = (bounds.height - 14) * min(max(value, 0), 1)
        knob.frame = CGRect(x: (bounds.width - 30) / 2, y: y, width: 30, height: 14)
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        update(from: touch)
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        update(from: touch)
        return true
    }

    private func update(from touch: UITouch) {
        let point = touch.location(in: self)
        value = min(max(point.y / max(bounds.height, 1), 0), 1)
        onChange?(value)
    }
}
