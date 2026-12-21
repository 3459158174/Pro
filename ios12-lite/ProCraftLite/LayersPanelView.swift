import UIKit

/// The layers panel, as the iPad app floats it at the top right: a header, one row a layer (its
/// thumbnail, its name, its blend mode's letter, a check for shown), a row for the background.
final class LayersPanelView: UIView {

    var session: CanvasSession? {
        didSet { reload() }
    }

    /// Called when the panel wants to be closed (the header's ×, not drawn yet, keeps the shape).
    var onClose: (() -> Void)?

    static let panelWidth: CGFloat = 306
    private let headerHeight: CGFloat = 42
    private let rowHeight: CGFloat = 52
    private let rowGap: CGFloat = 5
    private let padding: CGFloat = 10

    private let titleLabel = UILabel(frame: .zero)
    private let infoDot = UILabel(frame: .zero)
    private let plusButton = UIButton(type: .system)
    private let backgroundRow = LayerRowView(frame: .zero)
    private var rows: [LayerRowView] = []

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

        plusButton.setTitle("＋", for: .normal)
        plusButton.setTitleColor(.white, for: .normal)
        plusButton.titleLabel?.font = .systemFont(ofSize: 21, weight: .light)
        plusButton.addTarget(self, action: #selector(addLayer), for: .touchUpInside)
        addSubview(plusButton)

        backgroundRow.configure(name: "Background color", blend: nil, selected: false, shown: true)
        backgroundRow.thumbnail.backgroundColor = .white
        backgroundRow.onSelect = { [weak self] in self?.onClose?() }
        addSubview(backgroundRow)

        layer.borderWidth = 1
        layer.borderColor = UIColor(white: 1, alpha: 0.07).cgColor
    }

    required init?(coder: NSCoder) { return nil }

    // MARK: - Layers

    func reload() {
        guard let session = session else { return }
        let layers = session.layers()

        // one row a layer, the top layer first, as the app lists them
        for row in rows { row.removeFromSuperview() }
        rows = layers.reversed().map { info in
            let row = LayerRowView(frame: .zero)
            row.configure(name: info.name,
                          blend: "N",
                          selected: info.current,
                          shown: info.visible)
            row.onSelect = { [weak self] in
                _ = self?.session?.selectLayer(id: info.id)
                self?.reload()
            }
            row.onToggle = { [weak self] in
                _ = self?.session?.setLayerVisible(id: info.id, visible: !info.visible)
                self?.reload()
            }
            addSubview(row)
            return row
        }
        setNeedsLayout()
        superview?.setNeedsLayout()
    }

    @objc private func addLayer() {
        _ = session?.addLayer()
        reload()
    }

    // MARK: - Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        titleLabel.frame = CGRect(x: 14, y: 12, width: 90, height: 20)
        infoDot.frame = CGRect(x: 96, y: 16, width: 13, height: 13)
        plusButton.frame = CGRect(x: w - 44, y: 0, width: 40, height: headerHeight)

        var y = headerHeight + 2
        for row in rows {
            row.frame = CGRect(x: padding, y: y, width: w - padding * 2, height: rowHeight)
            y += rowHeight + rowGap
        }
        y += 2
        backgroundRow.frame = CGRect(x: padding, y: y, width: w - padding * 2, height: 46)
    }

    /// What the panel needs to be tall enough for the layers it has.
    func heightThatFits() -> CGFloat {
        headerHeight + 4 + CGFloat(rows.count) * (rowHeight + rowGap) + 48 + padding
    }
}

/// One row: a thumbnail, the layer's name, its blend mode's letter, and a check while it is shown.
final class LayerRowView: UIView {

    var onSelect: (() -> Void)?
    var onToggle: (() -> Void)?

    let thumbnail = UIView(frame: .zero)
    private let nameLabel = UILabel(frame: .zero)
    private let blendLabel = UILabel(frame: .zero)
    private let check = UIButton(type: .custom)
    private var selected = false
    private var shown = true

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 9
        backgroundColor = UIColor(white: 1, alpha: 0.06)

        thumbnail.layer.cornerRadius = 5
        thumbnail.clipsToBounds = true
        thumbnail.backgroundColor = UIColor(white: 0.29, alpha: 1)
        addSubview(thumbnail)

        nameLabel.textColor = .white
        nameLabel.font = .systemFont(ofSize: 13.5)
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

        let tap = UITapGestureRecognizer(target: self, action: #selector(pickRow))
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { return nil }

    func configure(name: String, blend: String?, selected: Bool, shown: Bool) {
        nameLabel.text = name
        nameLabel.font = .systemFont(ofSize: 13.5, weight: selected ? .semibold : .regular)
        blendLabel.text = blend ?? ""
        blendLabel.isHidden = blend == nil
        self.selected = selected
        self.shown = shown
        backgroundColor = selected ? UIColor(red: 0.04, green: 0.52, blue: 1, alpha: 1)
                                   : UIColor(white: 1, alpha: 0.06)
        check.alpha = shown ? 1 : 0.25
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height, w = bounds.width
        thumbnail.frame = CGRect(x: 6, y: (h - 40) / 2, width: 46, height: 40)
        nameLabel.frame = CGRect(x: 62, y: 0, width: w - 62 - 60, height: h)
        blendLabel.frame = CGRect(x: w - 60, y: 0, width: 16, height: h)
        check.frame = CGRect(x: w - 32, y: (h - 19) / 2, width: 19, height: 19)
    }

    @objc private func pickRow() { onSelect?() }
    @objc private func toggle() { onToggle?() }
}
