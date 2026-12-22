import UIKit

/// The brush library, laid out as the iPad app's: a panel 440 wide with a column of sets 168 wide
/// on the left and the picked set's brushes as 80-high rows on the right, each a sample stroke
/// with the brush's name on a dark pill at its top left. A row chosen is filled with the accent.
/// (ios/ProCraft/BrushLibrary.swift: `libraryWidth`, `setsWidth`, `brushHeight`, `brushGap`.)
final class BrushLibraryPanel: UIView, UITableViewDataSource, UITableViewDelegate {

    private enum Metric {
        static let width: CGFloat = 440
        static let setsWidth: CGFloat = 168
        static let header: CGFloat = 64
        static let brushHeight: CGFloat = 80
        static let brushGap: CGFloat = 8
        static let corner: CGFloat = 35
    }

    private enum Ink {
        static let panel = UIColor(red: 0x1E / 255, green: 0x1E / 255, blue: 0x1E / 255, alpha: 0.97)
        static let title = UIColor(red: 0xC7 / 255, green: 0xC7 / 255, blue: 0xC7 / 255, alpha: 1)
        static let row = UIColor(red: 0x30 / 255, green: 0x30 / 255, blue: 0x30 / 255, alpha: 1)
        static let accent = UIColor(red: 0, green: 0x76 / 255, blue: 0xFD / 255, alpha: 1)
        static let pill = UIColor(white: 0, alpha: 0.5)
    }

    var onStudio: (() -> Void)?
    var onManage: (() -> Void)?

    private let titleLabel = UILabel(frame: .zero)
    private let studioButton = UIButton(type: .custom)
    private let manageButton = UIButton(type: .custom)
    private let setsTable = UITableView(frame: .zero, style: .plain)
    private let brushesTable = UITableView(frame: .zero, style: .plain)

    private weak var session: CanvasSession?
    private var sets: [BrushSetInfo] = []
    private var shownSet = 0
    private var current: BrushInfo?
    private var previews: [String: UIImage] = [:]
    private var previewsAsked: Set<String> = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Ink.panel
        layer.cornerRadius = Metric.corner
        if #available(iOS 13.0, *) {
            layer.cornerCurve = .continuous
        }
        layer.masksToBounds = true

        titleLabel.text = "Brush Library"
        titleLabel.textColor = Ink.title
        titleLabel.font = .systemFont(ofSize: 24, weight: .bold)
        addSubview(titleLabel)

        studioButton.setTitle("Studio", for: .normal)
        studioButton.setTitleColor(.white, for: .normal)
        studioButton.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        studioButton.backgroundColor = UIColor(red: 0, green: 0x76 / 255, blue: 0xFD / 255, alpha: 1)
        studioButton.layer.cornerRadius = 12
        studioButton.addTarget(self, action: #selector(studioTapped), for: .touchUpInside)
        addSubview(studioButton)

        manageButton.setTitle("⋯", for: .normal)
        manageButton.setTitleColor(UIColor(red: 0xC7 / 255, green: 0xC7 / 255, blue: 0xC7 / 255, alpha: 1), for: .normal)
        manageButton.titleLabel?.font = .systemFont(ofSize: 22, weight: .bold)
        manageButton.addTarget(self, action: #selector(manageTapped), for: .touchUpInside)
        addSubview(manageButton)

        for table in [setsTable, brushesTable] {
            table.dataSource = self
            table.delegate = self
            table.backgroundColor = .clear
            table.separatorStyle = .none
            table.showsVerticalScrollIndicator = false
            table.alwaysBounceVertical = true
            table.register(BrushSetCell.self, forCellReuseIdentifier: BrushSetCell.reuse)
            table.register(BrushRowCell.self, forCellReuseIdentifier: BrushRowCell.reuse)
            table.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: 16, right: 0)
            addSubview(table)
        }
        setsTable.frame = CGRect(x: 0, y: Metric.header, width: Metric.setsWidth, height: bounds.height - Metric.header)
        brushesTable.frame = CGRect(x: Metric.setsWidth, y: Metric.header,
                                    width: bounds.width - Metric.setsWidth, height: bounds.height - Metric.header)
    }

    required init?(coder: NSCoder) { return nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        titleLabel.frame = CGRect(x: 24, y: 19, width: bounds.width - 150, height: 30)
        studioButton.frame = CGRect(x: bounds.width - 112, y: 17, width: 66, height: 30)
        manageButton.frame = CGRect(x: bounds.width - 42, y: 14, width: 36, height: 36)
        setsTable.frame = CGRect(x: 0, y: Metric.header, width: Metric.setsWidth, height: bounds.height - Metric.header)
        brushesTable.frame = CGRect(x: Metric.setsWidth, y: Metric.header,
                                    width: bounds.width - Metric.setsWidth, height: bounds.height - Metric.header)
    }

    // MARK: - Data

    @objc private func studioTapped() { onStudio?() }
    @objc private func manageTapped() { onManage?() }

    /// Re-reads the library and drops cached previews (after editing a brush).
    func reloadAll(session: CanvasSession) {
        previews.removeAll()
        previewsAsked.removeAll()
        show(session: session)
    }

    func show(session: CanvasSession) {
        self.session = session
        sets = session.brushLibrary()
        current = session.currentBrush()
        let shown = Int(current?.set ?? 0)
        shownSet = sets.isEmpty ? 0 : min(max(shown, 0), sets.count - 1)
        setsTable.reloadData()
        brushesTable.reloadData()
    }

    private func previewKey(_ brush: BrushInfo) -> String {
        return "\(brush.set):\(brush.index)"
    }

    private func askPreview(_ brush: BrushInfo) {
        let key = previewKey(brush)
        guard previews[key] == nil, !previewsAsked.contains(key), let session = session else { return }
        previewsAsked.insert(key)
        let set = brush.set
        let index = brush.index
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let thumb = session.brushPreview(set: set, index: index, width: 260, height: 80)
            let image = thumb.flatMap { PcImage.rgba($0.rgba, width: $0.width, height: $0.height) }
            DispatchQueue.main.async {
                guard let self = self else { return }
                if let image = image {
                    self.previews[key] = image
                }
                if self.shownSet == Int(set) {
                    self.brushesTable.reloadData()
                }
            }
        }
    }

    // MARK: - Tables

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if tableView === setsTable { return sets.count }
        guard shownSet < sets.count else { return 0 }
        return sets[shownSet].brushes.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if tableView === setsTable {
            let cell = tableView.dequeueReusableCell(withIdentifier: BrushSetCell.reuse, for: indexPath) as! BrushSetCell
            cell.configure(name: sets[indexPath.row].name, chosen: indexPath.row == shownSet)
            return cell
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: BrushRowCell.reuse, for: indexPath) as! BrushRowCell
        guard shownSet < sets.count, indexPath.row < sets[shownSet].brushes.count else { return cell }
        let brush = sets[shownSet].brushes[indexPath.row]
        let selected = current.map { $0.set == brush.set && $0.index == brush.index } ?? false
        let key = previewKey(brush)
        cell.configure(brush: brush, chosen: selected, preview: previews[key])
        if previews[key] == nil {
            askPreview(brush)
        }
        return cell
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        if tableView === setsTable { return 42 }
        return Metric.brushHeight + Metric.brushGap
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        if tableView === setsTable {
            shownSet = indexPath.row
            setsTable.reloadData()
            brushesTable.reloadData()
            brushesTable.setContentOffset(.zero, animated: false)
            return
        }
        guard shownSet < sets.count, indexPath.row < sets[shownSet].brushes.count, let session = session else { return }
        let brush = sets[shownSet].brushes[indexPath.row]
        if session.selectBrush(set: brush.set, index: brush.index) {
            current = brush
            brushesTable.reloadData()
        }
    }
}

/// One row of the sets column: its name, lit and on a pill when it is the set shown.
final class BrushSetCell: UITableViewCell {

    static let reuse = "brush.set"

    private let pill = UIView(frame: .zero)
    private let nameLabel = UILabel(frame: .zero)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        selectionStyle = .none

        pill.layer.cornerRadius = 17
        contentView.addSubview(pill)
        nameLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        nameLabel.lineBreakMode = .byTruncatingTail
        contentView.addSubview(nameLabel)
    }

    required init?(coder: NSCoder) { return nil }

    func configure(name: String, chosen: Bool) {
        nameLabel.text = name
        nameLabel.textColor = chosen ? .white : UIColor(red: 0xC7 / 255, green: 0xC7 / 255, blue: 0xC7 / 255, alpha: 1)
        pill.backgroundColor = chosen ? UIColor(red: 0, green: 0x76 / 255, blue: 0xFD / 255, alpha: 1) : .clear
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        pill.frame = CGRect(x: 8, y: 3, width: bounds.width - 16, height: 36)
        nameLabel.frame = CGRect(x: 20, y: 0, width: bounds.width - 40, height: bounds.height)
    }
}

/// One row of the brushes column: the brush's sample stroke across an 80-high card with its name
/// on a dark pill at the top left; the row chosen is filled with the accent.
final class BrushRowCell: UITableViewCell {

    static let reuse = "brush.row"

    private let card = UIView(frame: .zero)
    private let preview = UIImageView(frame: .zero)
    private let pill = UIView(frame: .zero)
    private let nameLabel = UILabel(frame: .zero)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        selectionStyle = .none

        card.layer.cornerRadius = 12
        card.clipsToBounds = true
        card.backgroundColor = UIColor(red: 0x30 / 255, green: 0x30 / 255, blue: 0x30 / 255, alpha: 1)
        contentView.addSubview(card)

        preview.contentMode = .scaleAspectFit
        preview.backgroundColor = .clear
        card.addSubview(preview)

        pill.backgroundColor = UIColor(white: 0, alpha: 0.5)
        pill.layer.cornerRadius = 11
        card.addSubview(pill)
        nameLabel.font = .systemFont(ofSize: 14, weight: .medium)
        nameLabel.textColor = .white
        nameLabel.lineBreakMode = .byTruncatingTail
        card.addSubview(nameLabel)
    }

    required init?(coder: NSCoder) { return nil }

    func configure(brush: BrushInfo, chosen: Bool, preview image: UIImage?) {
        preview.image = image
        nameLabel.text = brush.name
        card.backgroundColor = chosen ? UIColor(red: 0, green: 0x76 / 255, blue: 0xFD / 255, alpha: 1)
                                     : UIColor(red: 0x30 / 255, green: 0x30 / 255, blue: 0x30 / 255, alpha: 1)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        card.frame = CGRect(x: 0, y: 4, width: bounds.width - 8, height: 80)
        preview.frame = card.bounds
        let font = UIFont.systemFont(ofSize: 14, weight: .medium)
        let textWidth = ((nameLabel.text ?? "") as NSString).size(withAttributes: [NSAttributedString.Key.font: font]).width
        let width = min(textWidth, max(0, card.bounds.width - 48))
        pill.frame = CGRect(x: 12, y: 8, width: width + 32, height: 24)
        nameLabel.frame = CGRect(x: 24, y: 8, width: width + 8, height: 24)
    }
}
