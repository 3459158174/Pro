import UIKit

/// The gallery, which is where the app starts: the iPad app's `GalleryView`, in UIKit.
///
/// The numbers are `Pc`'s in ios/ProCraft/Theme.swift and the arrangement is `GalleryHeader`'s and
/// `ArtworkCell`'s in GalleryView.swift: the title 36 bold at 32 in and 11 down, a 55-high title
/// row, the capsule of Select / Import / Photo (15 medium, 45 high), the round + 44 across 20 from
/// the edge, and a grid of cells as wide as the screen over its columns — a thumbnail 39 down, its
/// name 12 below it in 12 bold, its size under that in 10.
final class GalleryViewController: UIViewController,
    UICollectionViewDataSource, UICollectionViewDelegate, UICollectionViewDelegateFlowLayout {

    // MARK: - Pc, as measured

    private enum Metric {
        static let header: CGFloat = 55
        static let titleTop: CGFloat = 11
        static let titleIn: CGFloat = 32
        static let capsuleTop: CGFloat = 10
        static let capsuleHeight: CGFloat = 45
        static let round: CGFloat = 44
        static let trailing: CGFloat = 20
        static let roundGap: CGFloat = 12
        static let thumbTop: CGFloat = 39
        static let nameTop: CGFloat = 12
        static let thumbCorner: CGFloat = 8
        /// A cell's width is its pitch less 40, its thumbnail's box less 82 (CellSize in GalleryView).
        static let cellLess: CGFloat = 40
        static let thumbLess: CGFloat = 82
    }

    private enum Ink {
        static let background = UIColor(red: 0x21 / 255, green: 0x21 / 255, blue: 0x21 / 255, alpha: 1)
        static let title = UIColor(red: 0xF0 / 255, green: 0xF0 / 255, blue: 0xF0 / 255, alpha: 1)
        static let text = UIColor(red: 0xAA / 255, green: 0xAA / 255, blue: 0xAA / 255, alpha: 1)
        static let size = UIColor(red: 0x66 / 255, green: 0x66 / 255, blue: 0x66 / 255, alpha: 1)
        static let capsule = UIColor(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1C / 255, alpha: 1)
        static let capsuleEdge = UIColor(red: 0x39 / 255, green: 0x39 / 255, blue: 0x39 / 255, alpha: 1)
        static let rim = UIColor(red: 0x42 / 255, green: 0x42 / 255, blue: 0x42 / 255, alpha: 1)
        static let ring = UIColor(red: 0xCC / 255, green: 0xCC / 255, blue: 0xCC / 255, alpha: 1)
        static let accent = UIColor(red: 0x0F / 255, green: 0x7E / 255, blue: 0xFD / 255, alpha: 1)
    }

    /// Where the artworks are kept (Gallery.store in GalleryView.swift): Application Support/gallery.
    static let store: ArtworkStore = {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true, attributes: nil)
        return ArtworkStore.open(root: support.appendingPathComponent("gallery").path)
    }()

    private let headerView = UIView(frame: .zero)
    private let emptyLabel = UILabel(frame: .zero)
    private var collectionView: UICollectionView!
    private let flow = UICollectionViewFlowLayout()

    private var entries: [GalleryEntry] = []
    private var selecting = false
    private var selected: Set<String> = []
    private var headerActions: [GalleryAction] = []
    private var pitch: CGFloat = 0
    private var columns = 3
    /// The width and mode the title row was last built for: it is rebuilt only when one changes.
    private var headerBuilt: (width: CGFloat, selecting: Bool)?

    // MARK: - Life

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Ink.background

        headerView.backgroundColor = Ink.background
        view.addSubview(headerView)

        flow.minimumLineSpacing = 0
        flow.minimumInteritemSpacing = 0
        flow.sectionInset = .zero

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: flow)
        collectionView.backgroundColor = Ink.background
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.alwaysBounceVertical = true
        collectionView.showsVerticalScrollIndicator = false
        collectionView.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: 24, right: 0)
        collectionView.register(GalleryArtworkCell.self, forCellWithReuseIdentifier: GalleryArtworkCell.reuse)
        view.addSubview(collectionView)

        emptyLabel.text = "Tap + to start a new canvas"
        emptyLabel.font = .systemFont(ofSize: 17)
        emptyLabel.textColor = Ink.text
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        view.addSubview(emptyLabel)

        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // an artwork just left has been saved: its thumbnail and name are read again
        reload()
    }

    override var prefersStatusBarHidden: Bool { return true }
    override var prefersHomeIndicatorAutoHidden: Bool { return true }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.bounds.width, h = view.bounds.height
        guard w > 0, h > 0 else { return }
        headerView.frame = CGRect(x: 0, y: 0, width: w, height: Metric.header)
        collectionView.frame = CGRect(x: 0, y: Metric.header, width: w, height: h - Metric.header)
        emptyLabel.frame = collectionView.frame

        let count = max(Int(galleryColumns(width: Float(w), landscape: w > h)), 1)
        let next = w / CGFloat(count)
        if count != columns || abs(next - pitch) > 0.5 {
            columns = count
            pitch = next
            flow.invalidateLayout()
        }
        layoutHeader()
    }

    // MARK: - The title row

    /// Rebuilds the title row as the shared core lays it out (`gallery_header_fit`): the buttons that
    /// fit, the title shrunk beside them, and the round + 44 across at the edge.
    private func layoutHeader(force: Bool = false) {
        let w = view.bounds.width
        guard w > 0 else { return }
        if !force, let built = headerBuilt, abs(built.width - w) < 0.5, built.selecting == selecting {
            return
        }
        headerBuilt = (w, selecting)
        headerView.subviews.forEach { $0.removeFromSuperview() }
        headerActions = []

        let titleFont = UIFont.systemFont(ofSize: 36, weight: .bold)
        let titleWidth = ("ProCraft" as NSString).size(withAttributes: [.font: titleFont]).width
        let fit = galleryHeaderFit(width: Float(w),
                                   titleX: Float(Metric.titleIn),
                                   titleWidth: Float(titleWidth),
                                   selecting: selecting,
                                   landscape: w > view.bounds.height,
                                   inStack: false)

        let title = UILabel(frame: CGRect(x: Metric.titleIn,
                                          y: Metric.titleTop,
                                          width: CGFloat(fit.titleRoom),
                                          height: titleFont.lineHeight))
        title.text = "ProCraft"
        title.font = UIFont.systemFont(ofSize: 36 * CGFloat(fit.titleScale), weight: .bold)
        title.textColor = Ink.title
        title.lineBreakMode = .byTruncatingTail
        headerView.addSubview(title)

        // the capsule: its edge one point outside the buttons, as measured
        let capsule = UIView(frame: CGRect(x: CGFloat(fit.capsuleLeft) - 1,
                                           y: Metric.capsuleTop,
                                           width: CGFloat(fit.capsuleWidth) + 2,
                                           height: Metric.capsuleHeight))
        capsule.backgroundColor = Ink.capsule
        capsule.layer.cornerRadius = Metric.capsuleHeight / 2
        capsule.layer.borderWidth = 1
        capsule.layer.borderColor = Ink.capsuleEdge.cgColor
        capsule.clipsToBounds = true
        headerView.addSubview(capsule)

        var x: CGFloat = 1
        for (index, button) in fit.buttons.enumerated() {
            let control = UIButton(type: .custom)
            control.setTitle(button.label, for: .normal)
            control.setTitleColor(Ink.text, for: .normal)
            control.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
            control.frame = CGRect(x: x, y: 0, width: CGFloat(button.width), height: Metric.capsuleHeight)
            control.tag = index
            control.addTarget(self, action: #selector(headerButtonTapped(_:)), for: .touchUpInside)
            capsule.addSubview(control)
            headerActions.append(button.action)
            x += CGFloat(button.width)
        }

        // + : a circle 44 across, 12 before it, 20 from the edge
        let plus = UIButton(type: .custom)
        plus.frame = CGRect(x: w - Metric.trailing - Metric.round,
                            y: Metric.capsuleTop,
                            width: Metric.round,
                            height: Metric.round)
        plus.backgroundColor = Ink.capsule
        plus.layer.cornerRadius = Metric.round / 2
        plus.layer.borderWidth = 1
        plus.layer.borderColor = Ink.capsuleEdge.cgColor
        plus.addTarget(self, action: #selector(newTapped), for: .touchUpInside)
        let glyph = PcIconView(icon: PcIconData.add, tint: Ink.text)
        glyph.frame = CGRect(x: 2, y: 2, width: 40, height: 40)
        glyph.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        plus.addSubview(glyph)
        headerView.addSubview(plus)
    }

    // MARK: - The grid

    private func reload() {
        entries = GalleryViewController.store.list(folder: nil)
        collectionView.reloadData()
        emptyLabel.isHidden = !entries.isEmpty
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return entries.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let side = collectionView.bounds.width / CGFloat(columns)
        return CGSize(width: side, height: side)
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: GalleryArtworkCell.reuse,
                                                      for: indexPath) as! GalleryArtworkCell
        switch entries[indexPath.item] {
        case let .artwork(artwork):
            let chosen = selecting ? selected.contains(artwork.dir) : nil
            cell.configure(artwork: artwork, pitch: collectionView.bounds.width / CGFloat(columns), chosen: chosen)
        case let .stack(dir, name, artworks):
            let shown = artworks.first
            let top = shown ?? GalleryArtwork(dir: dir, name: name, width: 0, height: 0,
                                              modifiedMs: 0, turns: 0)
            let chosen = selecting ? selected.contains(dir) : nil
            cell.configure(artwork: top, pitch: collectionView.bounds.width / CGFloat(columns),
                           chosen: chosen, subtitle: "\(artworks.count) artworks")
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false)
        switch entries[indexPath.item] {
        case let .artwork(artwork):
            if selecting {
                toggle(artwork.dir)
            } else {
                open(artwork.dir)
            }
        case let .stack(dir, _, _):
            if selecting {
                toggle(dir)
            } else {
                notYet()
            }
        }
    }

    // MARK: - What the buttons do

    private func setSelecting(_ on: Bool) {
        selecting = on
        if !on { selected.removeAll() }
        layoutHeader(force: true)
        collectionView.reloadData()
    }

    private func toggle(_ dir: String) {
        if selected.contains(dir) {
            selected.remove(dir)
        } else {
            selected.insert(dir)
        }
        collectionView.reloadData()
    }

    @objc private func headerButtonTapped(_ sender: UIButton) {
        guard sender.tag < headerActions.count else { return }
        switch headerActions[sender.tag] {
        case .select:
            setSelecting(!selecting)
        case .delete:
            confirmDelete()
        case .duplicate:
            duplicateSelected()
        default:
            notYet()
        }
    }

    private func confirmDelete() {
        guard !selected.isEmpty else { return }
        let alert = UIAlertController(title: nil,
                                      message: "Delete \(selected.count) artwork(s)? This can't be undone.",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in
            guard let self = self else { return }
            for dir in self.selected {
                GalleryViewController.store.delete(dir: dir)
            }
            self.setSelecting(false)
            self.reload()
        })
        present(alert, animated: true, completion: nil)
    }

    private func duplicateSelected() {
        guard !selected.isEmpty else { return }
        for dir in selected {
            _ = GalleryViewController.store.duplicate(dir: dir)
        }
        setSelecting(false)
        reload()
    }

    @objc private func newTapped() {
        let dir = GalleryViewController.store.newFolder(folder: nil)
        let canvas = CanvasViewController()
        canvas.openedSession = CanvasSession(width: 2048, height: 1536)
        canvas.artworkDirectory = dir
        canvas.modalPresentationStyle = .fullScreen
        present(canvas, animated: false, completion: nil)
    }

    private func open(_ dir: String) {
        do {
            let session = try CanvasSession.open(dir: dir)
            let canvas = CanvasViewController()
            canvas.openedSession = session
            canvas.artworkDirectory = dir
            canvas.modalPresentationStyle = .fullScreen
            present(canvas, animated: false, completion: nil)
        } catch {
            let alert = UIAlertController(title: "Can't open the artwork",
                                          message: "\(error)",
                                          preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default, handler: nil))
            present(alert, animated: true, completion: nil)
        }
    }

    private func notYet() {
        let alert = UIAlertController(title: nil, message: "Not in this build yet.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default, handler: nil))
        present(alert, animated: true, completion: nil)
    }
}

/// A cell of the gallery's grid: the picture fitted in a square 39 down, its name 12 below it in
/// 12 bold, its size under that in 10. (ArtworkCell and Thumbnail in GalleryView.swift.)
final class GalleryArtworkCell: UICollectionViewCell {

    static let reuse = "gallery.artwork"

    private let thumbBox = UIView(frame: .zero)
    private let picture = UIImageView(frame: .zero)
    private let nameLabel = UILabel(frame: .zero)
    private let sizeLabel = UILabel(frame: .zero)
    private let check = UIView(frame: .zero)
    private let tick = PcIconView(icon: PcIconData.menuTick, tint: .white)
    private var stamp = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        contentView.backgroundColor = .clear

        thumbBox.backgroundColor = .clear
        thumbBox.layer.shadowColor = UIColor.black.cgColor
        thumbBox.layer.shadowOpacity = 0.27
        thumbBox.layer.shadowRadius = 2
        thumbBox.layer.shadowOffset = CGSize(width: 0, height: 5)
        contentView.addSubview(thumbBox)

        picture.contentMode = .scaleAspectFit
        picture.backgroundColor = .white
        picture.layer.cornerRadius = 8
        picture.clipsToBounds = true
        picture.layer.borderWidth = 1
        picture.layer.borderColor = UIColor(red: 0x42 / 255, green: 0x42 / 255, blue: 0x42 / 255, alpha: 1).cgColor
        thumbBox.addSubview(picture)

        nameLabel.font = .systemFont(ofSize: 12, weight: .bold)
        nameLabel.textColor = UIColor(red: 0xAA / 255, green: 0xAA / 255, blue: 0xAA / 255, alpha: 1)
        nameLabel.textAlignment = .center
        nameLabel.lineBreakMode = .byTruncatingTail
        contentView.addSubview(nameLabel)

        sizeLabel.font = .systemFont(ofSize: 10)
        sizeLabel.textColor = UIColor(red: 0x66 / 255, green: 0x66 / 255, blue: 0x66 / 255, alpha: 1)
        sizeLabel.textAlignment = .center
        contentView.addSubview(sizeLabel)

        check.isUserInteractionEnabled = false
        check.isHidden = true
        tick.frame = CGRect(x: 2, y: 2, width: 10, height: 10)
        check.addSubview(tick)
        thumbBox.addSubview(check)
    }

    required init?(coder: NSCoder) { return nil }

    func configure(artwork: GalleryArtwork, pitch: CGFloat, chosen: Bool?, subtitle: String? = nil) {
        let box = CGSize(width: pitch - 40, height: pitch - 82)
        thumbBox.frame = CGRect(x: 20, y: 39, width: box.width, height: box.height)

        // a picture 165 across at its widest on a 248 pitch: its square is the box's height less 1
        let side = max(box.height - 1, 0)
        let ratio: CGFloat
        if artwork.width > 0 && artwork.height > 0 {
            let wide = artwork.turns % 2 == 0
            ratio = wide ? CGFloat(artwork.width) / CGFloat(artwork.height)
                         : CGFloat(artwork.height) / CGFloat(artwork.width)
        } else {
            ratio = 1
        }
        let shown = ratio <= 1 ? CGSize(width: side * ratio, height: side)
                               : CGSize(width: side, height: side / ratio)
        picture.frame = CGRect(x: (box.width - shown.width) / 2,
                               y: (box.height - shown.height) / 2,
                               width: shown.width, height: shown.height)
        thumbBox.layer.shadowPath = UIBezierPath(roundedRect: picture.frame, cornerRadius: 8).cgPath

        nameLabel.text = artwork.name
        let nameFont = UIFont.systemFont(ofSize: 12, weight: .bold)
        nameLabel.font = nameFont
        nameLabel.frame = CGRect(x: 0, y: 39 + box.height + 12, width: pitch, height: nameFont.lineHeight)
        sizeLabel.text = subtitle ?? (artwork.width > 0 ? "\(artwork.width) × \(artwork.height)px" : "")
        sizeLabel.frame = CGRect(x: 0, y: nameLabel.frame.maxY + 2, width: pitch, height: 12)

        check.frame = CGRect(x: picture.frame.maxX - 10 - 14,
                             y: picture.frame.minY + 10,
                             width: 14, height: 14)
        check.layer.cornerRadius = 7
        check.layer.borderWidth = 0
        if let chosen = chosen {
            check.isHidden = false
            tick.isHidden = !chosen
            check.backgroundColor = chosen ? UIColor(red: 0x0F / 255, green: 0x7E / 255,
                                                     blue: 0xFD / 255, alpha: 1) : .clear
            check.layer.borderColor = UIColor(red: 0xCC / 255, green: 0xCC / 255,
                                              blue: 0xCC / 255, alpha: 1).cgColor
            check.layer.borderWidth = chosen ? 0 : 1
            nameLabel.textColor = chosen ? .white : UIColor(red: 0xAA / 255, green: 0xAA / 255,
                                                             blue: 0xAA / 255, alpha: 1)
        } else {
            check.isHidden = true
            tick.isHidden = true
        }

        // read again only when the artwork has changed since it was last shown (it is saved when left)
        let now = "\(artwork.dir)|\(artwork.modifiedMs)"
        guard now != stamp else { return }
        stamp = now
        let path = (artwork.dir as NSString).appendingPathComponent("thumbnail.png")
        picture.image = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let image = UIImage(contentsOfFile: path)
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.stamp == now else { return }
                self.picture.image = image
            }
        }
    }
}
