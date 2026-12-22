import UIKit

/// The layers panel, as the iPad app floats it at the top right: a header (with add and more), one
/// row a layer (its live thumbnail, its name, its blend mode's letter, a check for shown), a row
/// for the background, then the current layer's opacity and blend mode.
final class LayersPanelView: UIView {

    var session: CanvasSession? {
        didSet { reload() }
    }

    var onMenu: (() -> Void)?
    var onBlend: (() -> Void)?
    var onOpacity: ((Float) -> Void)?

    static let panelWidth: CGFloat = 306
    private let headerHeight: CGFloat = 42
    private let rowHeight: CGFloat = 52
    private let rowGap: CGFloat = 5
    private let padding: CGFloat = 10

    private let titleLabel = UILabel(frame: .zero)
    private let infoDot = UILabel(frame: .zero)
    private let menuButton = UIButton(type: .system)
    private let plusButton = UIButton(type: .system)
    private let backgroundRow = LayerRowView(frame: .zero)
    private let opacitySlider = PanelSlider(frame: .zero)
    private let blendButton = PanelActionButton(frame: .zero)
    private var rows: [LayerRowView] = []
    private var blendNames: [UInt32: String] = [:]
    private var blendList: [BlendModeInfo] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0.11, green: 0.106, blue: 0.125, alpha: 1)
        layer.cornerRadius = 16
        if #available(iOS 13.0, *) {
            layer.cornerCurve = .continuous
        }

        titleLabel.text = "Layers"
        titleLabel.textColor = .white
        titleLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        addSubview(titleLabel)

        infoDot.text = "i"
        infoDot.textAlignment = .center
        infoDot.textColor = UIColor(red: 0.11, green: 0.106, blue: 0.125, alpha: 1)
        infoDot.font = .systemFont(ofSize: 9, weight: .bold)
        infoDot.backgroundColor = UIColor(white: 1, alpha: 0.28)
        infoDot.layer.cornerRadius = 6.5
        infoDot.clipsToBounds = true
        addSubview(infoDot)

        menuButton.setTitle("⋯", for: .normal)
        menuButton.setTitleColor(.white, for: .normal)
        menuButton.titleLabel?.font = .systemFont(ofSize: 20, weight: .bold)
        menuButton.addTarget(self, action: #selector(menuTapped), for: .touchUpInside)
        addSubview(menuButton)

        plusButton.setTitle("＋", for: .normal)
        plusButton.setTitleColor(.white, for: .normal)
        plusButton.titleLabel?.font = .systemFont(ofSize: 21, weight: .light)
        plusButton.addTarget(self, action: #selector(addLayer), for: .touchUpInside)
        addSubview(plusButton)

        backgroundRow.configure(name: "Background color", blend: nil, selected: false, shown: true)
        backgroundRow.thumbnail.backgroundColor = .white
        backgroundRow.onSelect = { [weak self] in
            // the background row opens the canvas colour: clears the layer pick, kept as a no-op
            self?.reload()
        }
        addSubview(backgroundRow)

        opacitySlider.title = "Layer Opacity"
        opacitySlider.range = 0...1
        opacitySlider.isHidden = true
        opacitySlider.onChange = { [weak self] value in
            guard let self = self, let session = self.session,
                  let current = session.layers().first(where: { $0.current }) else { return }
            _ = session.setLayerOpacity(id: current.id, opacity: value, done: false)
        }
        opacitySlider.onEnd = { [weak self] value in
            guard let self = self, let session = self.session,
                  let current = session.layers().first(where: { $0.current }) else { return }
            _ = session.setLayerOpacity(id: current.id, opacity: value, done: true)
        }
        addSubview(opacitySlider)

        blendButton.setTitle("Blend: Normal", for: .normal)
        blendButton.setTitleColor(.white, for: .normal)
        blendButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        blendButton.backgroundColor = UIColor(white: 1, alpha: 0.08)
        blendButton.layer.cornerRadius = 9
        blendButton.onTap = { [weak self] in self?.onBlend?() }
        addSubview(blendButton)

        blendList = blendModes()
        for mode in blendList { blendNames[mode.id] = mode.name }

        layer.borderWidth = 1
        layer.borderColor = UIColor(white: 1, alpha: 0.07).cgColor
    }

    required init?(coder: NSCoder) { return nil }

    // MARK: - Layers

    func reload() {
        guard let session = session else { return }
        let layers = session.layers()
        let current = layers.first(where: { $0.current })

        for row in rows { row.removeFromSuperview() }
        rows = layers.reversed().map { info in
            let row = LayerRowView(frame: .zero)
            let blendName = blendNames[info.blend] ?? "Normal"
            let letter = blendName == "Normal" ? "N" : String(blendName.prefix(1))
            row.configure(name: info.name, blend: letter, selected: info.current, shown: info.visible)
            row.setLayerID(info.id)
            row.onSelect = { [weak self] in
                _ = self?.session?.selectLayer(id: info.id)
                self?.reload()
            }
            row.onToggle = { [weak self] in
                _ = self?.session?.setLayerVisible(id: info.id, visible: !info.visible)
                self?.reload()
            }
            row.onMenuTap = { [weak self] in self?.onMenu?() }
            addSubview(row)
            // the layer's thumbnail is rendered by the core
            DispatchQueue.global(qos: .userInitiated).async { [weak row] in
                let thumb = session.layerThumbnail(id: info.id, maxSide: 96)
                let image = thumb.flatMap { PcImage.ui(from: $0) }
                DispatchQueue.main.async {
                    guard let row = row, row.representedID == info.id else { return }
                    row.setThumbnail(image)
                }
            }
            return row
        }

        if let current = current {
            opacitySlider.isHidden = false
            opacitySlider.value = current.opacity
            blendButton.isHidden = false
            blendButton.setTitle("Blend: \(blendNames[current.blend] ?? "Normal")", for: .normal)
        } else {
            opacitySlider.isHidden = true
            blendButton.isHidden = true
        }
        setNeedsLayout()
        superview?.setNeedsLayout()
        superview?.layoutIfNeeded()
    }

    @objc private func addLayer() {
        _ = session?.addLayer()
        reload()
    }

    @objc private func menuTapped() { onMenu?() }

    // MARK: - Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        titleLabel.frame = CGRect(x: 14, y: 12, width: 90, height: 20)
        infoDot.frame = CGRect(x: 88, y: 16, width: 13, height: 13)
        menuButton.frame = CGRect(x: w - 76, y: 0, width: 38, height: headerHeight)
        plusButton.frame = CGRect(x: w - 40, y: 0, width: 36, height: headerHeight)

        var y = headerHeight + 2
        for row in rows {
            row.frame = CGRect(x: padding, y: y, width: w - padding * 2, height: rowHeight)
            y += rowHeight + rowGap
        }
        y += 2
        backgroundRow.frame = CGRect(x: padding, y: y, width: w - padding * 2, height: 42)
        y += 48
        if !opacitySlider.isHidden {
            opacitySlider.frame = CGRect(x: padding, y: y, width: w - padding * 2, height: 58)
            y += 60
        }
        if !blendButton.isHidden {
            blendButton.frame = CGRect(x: padding, y: y, width: w - padding * 2, height: 38)
        }
    }

    /// What the panel needs to be tall enough for the layers it has.
    func heightThatFits() -> CGFloat {
        let extra: CGFloat = 48 + 60 + 44
        return headerHeight + 4 + CGFloat(rows.count) * (rowHeight + rowGap) + extra + padding
    }
}

/// One row: a thumbnail, the layer's name, its blend mode's letter, and a check while it is shown.
final class LayerRowView: UIView {

    var onSelect: (() -> Void)?
    var onToggle: (() -> Void)?
    var onMenuTap: (() -> Void)?
    private(set) var representedID: UInt64 = 0

    let thumbnail = UIView(frame: .zero)
    private let thumbImage = UIImageView(frame: .zero)
    private let nameLabel = UILabel(frame: .zero)
    private let blendLabel = UILabel(frame: .zero)
    private let check = UIButton(type: .custom)
    private let moreButton = UIButton(type: .custom)

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 9
        backgroundColor = UIColor(white: 1, alpha: 0.06)

        thumbnail.layer.cornerRadius = 5
        thumbnail.clipsToBounds = true
        thumbnail.backgroundColor = UIColor(white: 0.29, alpha: 1)
        addSubview(thumbnail)
        thumbImage.contentMode = .scaleAspectFit
        thumbImage.frame = thumbnail.bounds
        thumbImage.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        thumbnail.addSubview(thumbImage)

        nameLabel.textColor = .white
        nameLabel.font = .systemFont(ofSize: 13.5)
        nameLabel.lineBreakMode = .byTruncatingTail
        addSubview(nameLabel)

        blendLabel.textColor = UIColor(white: 1, alpha: 0.55)
        blendLabel.font = .systemFont(ofSize: 12)
        addSubview(blendLabel)

        check.setTitle("✓", for: .normal)
        check.setTitleColor(UIColor(red: 0.11, green: 0.106, blue: 0.125, alpha: 1), for: .normal)
        check.titleLabel?.font = .systemFont(ofSize: 11, weight: .bold)
        check.backgroundColor = UIColor(white: 0.9, alpha: 1)
        check.layer.cornerRadius = 9.5
        check.addTarget(self, action: #selector(toggle), for: .touchUpInside)
        addSubview(check)

        moreButton.setTitle("⋯", for: .normal)
        moreButton.setTitleColor(UIColor(white: 1, alpha: 0.6), for: .normal)
        moreButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .bold)
        moreButton.addTarget(self, action: #selector(moreTapped), for: .touchUpInside)
        addSubview(moreButton)

        let tap = UITapGestureRecognizer(target: self, action: #selector(pickRow))
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { return nil }

    func configure(name: String, blend: String?, selected: Bool, shown: Bool) {
        nameLabel.text = name
        nameLabel.font = .systemFont(ofSize: 13.5, weight: selected ? .semibold : .regular)
        blendLabel.text = blend ?? ""
        blendLabel.isHidden = blend == nil
        backgroundColor = selected ? UIColor(red: 0.04, green: 0.52, blue: 1, alpha: 1)
                                   : UIColor(white: 1, alpha: 0.06)
        check.alpha = shown ? 1 : 0.25
    }

    /// Tags the row with the layer's id so a late thumbnail only lands on the right row.
    func setLayerID(_ id: UInt64) {
        representedID = id
    }

    func setThumbnail(_ image: UIImage?) {
        thumbImage.image = image
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height, w = bounds.width
        thumbnail.frame = CGRect(x: 6, y: (h - 40) / 2, width: 46, height: 40)
        nameLabel.frame = CGRect(x: 60, y: 0, width: w - 60 - 78, height: h)
        blendLabel.frame = CGRect(x: w - 78, y: 0, width: 16, height: h)
        check.frame = CGRect(x: w - 30, y: (h - 19) / 2, width: 19, height: 19)
        moreButton.frame = CGRect(x: w - 54, y: 0, width: 26, height: h)
    }

    @objc private func pickRow() { onSelect?() }
    @objc private func toggle() { onToggle?() }
    @objc private func moreTapped() {
        onSelect?()
        onMenuTap?()
    }
}
