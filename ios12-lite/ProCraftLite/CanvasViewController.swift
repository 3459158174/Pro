import UIKit

/// The canvas screen, measured from the iPad app rather than guessed at: the numbers are `Pc`'s in
/// ios/ProCraft/Theme.swift, and the arrangement is `TopBar` and `SideBar`'s in Chrome.swift.
///
///   bar 44 high, its margin 40, Gallery 58 wide, buttons 44 × 38, the action disc 32, the colour
///   dot 31, the side bar 51 × 519 with 20 to its corners, the panels' corner 35.
final class CanvasViewController: UIViewController {

    // Pc, as measured
    private enum Metric {
        static let barHeight: CGFloat = 44
        static let barMargin: CGFloat = 40
        static let galleryWidth: CGFloat = 58
        static let buttonWidth: CGFloat = 44
        static let buttonHeight: CGFloat = 38
        static let colorDot: CGFloat = 31
        static let panelWidth: CGFloat = 304
        static let panelCorner: CGFloat = 35
        static let panelGap: CGFloat = 12
    }

    // Pc's colours, dark interface
    private enum Ink {
        static let bar = UIColor(red: 0.11, green: 0.11, blue: 0.11, alpha: 0.9)          // 0xE61C1C1C
        static let barText = UIColor(red: 0.667, green: 0.667, blue: 0.667, alpha: 1)     // 0xFFAAAAAA
        static let barGlyph = UIColor(red: 0.78, green: 0.78, blue: 0.78, alpha: 1)       // 0xFFC7C7C7
        static let accent = UIColor(red: 0, green: 0.463, blue: 0.992, alpha: 1)          // 0xFF0076FD
        static let disc = UIColor(red: 0.078, green: 0.078, blue: 0.078, alpha: 1)        // 0xFF141414
        static let actionGlyph = UIColor(red: 0.588, green: 0.588, blue: 0.588, alpha: 1) // 0xFF969696
        static let colorRing = UIColor(red: 0.588, green: 0.588, blue: 0.588, alpha: 1)   // 0xFF969696
    }

    private let canvas = CanvasView(frame: .zero)
    private var session: CanvasSession?
    let tools = CanvasTools()

    /// An artwork opened from the gallery, and the folder it is kept in: set by the gallery before
    /// this screen shows. Left out, a new canvas is made.
    var openedSession: CanvasSession?
    var artworkDirectory: String?

    private let topBar = UIVisualEffectView(effect: UIBlurEffect(style: .dark))
    private let galleryLabel = UILabel(frame: .zero)
    private let sideBar = SideBarView(frame: .zero)
    private let layersPanel = LayersPanelView(frame: .zero)
    private let brushPanel = BrushLibraryPanel(frame: .zero)
    private let colourPanel = ColourPanelView(frame: .zero)
    private let colorButton = UIButton(type: .custom)

    /// The brush library and the brushes in use are kept here (as CanvasModel.brushesDir keeps them).
    static var brushesDir: String {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = support.appendingPathComponent("brushes")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.path
    }

    private var tool: ToolKind = .paint
    private var barsHidden = false

    private var actionButtons: [BarButton] = []
    private var toolButtons: [BarButton] = []

    // MARK: - Life

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.11, green: 0.11, blue: 0.11, alpha: 1) // Pc.surround
        view.addSubview(canvas)
        buildTopBar()
        buildSideBar()
        buildLayersPanel()
        buildPanels()
        installSession()
    }

    override var prefersStatusBarHidden: Bool { return true }
    override var prefersHomeIndicatorAutoHidden: Bool { return true }

    private func installSession() {
        canvas.frame = view.bounds
        canvas.layoutIfNeeded()
        let artwork: CanvasSession
        if let opened = openedSession {
            artwork = opened
        } else {
            artwork = CanvasSession(width: 2048, height: 1536)
            artwork.setBrushSize(slider: 0.25)
            artwork.setBrushOpacity(slider: 1)
            artwork.setColor(r: 0.10, g: 0.10, b: 0.12)
        }
        // the brush library the app ships with (and the choices kept from before)
        _ = artwork.openBrushes(dir: CanvasViewController.brushesDir)
        session = artwork
        tools.bind(session: artwork)
        canvas.session = artwork
        artwork.setDisplayScale(pixelsPerPoint: Float(UIScreen.main.scale))
        canvas.attach(session: artwork)
        artwork.fitView()
        layersPanel.session = artwork
        tool = artwork.info().tool
        refreshToolButtons()
        let colour = artwork.color()
        if colour.count >= 3 {
            colourPanel.setRGB(colour)
            updateColorDot(r: colour[0], g: colour[1], b: colour[2])
        }
    }

    // MARK: - Top bar

    private func buildTopBar() {
        topBar.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: Metric.barHeight)
        topBar.autoresizingMask = [.flexibleWidth]
        view.addSubview(topBar)
        let tint = UIView(frame: .zero)
        tint.backgroundColor = Ink.bar
        tint.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        topBar.contentView.addSubview(tint)

        galleryLabel.text = "Gallery"
        galleryLabel.font = .systemFont(ofSize: 18, weight: .medium)
        galleryLabel.textColor = Ink.barText
        galleryLabel.isUserInteractionEnabled = true
        galleryLabel.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(galleryTapped)))
        topBar.contentView.addSubview(galleryLabel)

        // the left half: actions, adjustments, selection, transform
        let actions: [(PcIconData.Icon, Selector)] = [
            (PcIconData.actions, #selector(actionsTapped)),
            (PcIconData.adjustments, #selector(adjustTapped)),
            (PcIconData.selection, #selector(selectionTapped)),
            (PcIconData.transform, #selector(transformTapped)),
        ]
        actionButtons = actions.map { entry in
            let button = BarButton(icon: entry.0, style: .action, glyph: 36, selected: false)
            button.addTarget(self, action: entry.1, for: .touchUpInside)
            topBar.contentView.addSubview(button)
            return button
        }

        // the right half: brush, smudge, erase, layers — counted from the right edge
        let tools: [(PcIconData.Icon, Selector, Bool)] = [
            (PcIconData.brush, #selector(brushTapped), true),
            (PcIconData.smudge, #selector(smudgeTapped), false),
            (PcIconData.erase, #selector(eraseTapped), false),
            (PcIconData.layers, #selector(layersTapped), false),
        ]
        toolButtons = tools.map { entry in
            let button = BarButton(icon: entry.0, style: .tool, glyph: 44, selected: entry.2)
            button.addTarget(self, action: entry.1, for: .touchUpInside)
            topBar.contentView.addSubview(button)
            return button
        }

        colorButton.backgroundColor = UIColor(white: 0.1, alpha: 1)
        colorButton.layer.cornerRadius = Metric.colorDot / 2
        colorButton.layer.borderColor = Ink.colorRing.cgColor
        colorButton.layer.borderWidth = 1
        colorButton.addTarget(self, action: #selector(colourTapped), for: .touchUpInside)
        topBar.contentView.addSubview(colorButton)
    }

    private func buildSideBar() {
        sideBar.onSizeChange = { [weak self] value in
            self?.session?.setBrushSize(slider: Float(value))
        }
        sideBar.onOpacityChange = { [weak self] value in
            self?.session?.setBrushOpacity(slider: Float(value))
        }
        sideBar.onUndo = { [weak self] in _ = self?.session?.undo() }
        sideBar.onRedo = { [weak self] in _ = self?.session?.redo() }
        view.addSubview(sideBar)
    }

    private func buildLayersPanel() {
        layersPanel.isHidden = true
        layersPanel.layer.cornerRadius = Metric.panelCorner
        layersPanel.clipsToBounds = true
        view.addSubview(layersPanel)
    }

    private func buildPanels() {
        brushPanel.isHidden = true
        colourPanel.isHidden = true
        view.addSubview(brushPanel)
        view.addSubview(colourPanel)

        brushPanel.onStudio = { [weak self] in
            self?.tools.openStudio()
        }
        brushPanel.onManage = { [weak self] in
            guard let self = self else { return }
            self.tools.openBrushManager(source: self.brushPanel)
        }
        layersPanel.onMenu = { [weak self] in
            guard let self = self else { return }
            self.tools.openLayerMenu(source: self.layersPanel)
        }
        layersPanel.onBlend = { [weak self] in
            guard let self = self else { return }
            self.tools.openBlendMenu(source: self.layersPanel)
        }
        tools.host = self
        tools.canvasView = canvas
        tools.onLayersChanged = { [weak self] in
            guard let self = self else { return }
            self.layersPanel.reload()
            self.view.setNeedsLayout()
        }
        tools.onBrushesChanged = { [weak self] in
            guard let self = self, let session = self.session else { return }
            self.brushPanel.reloadAll(session: session)
            self.layersPanel.reload()
        }
        tools.onArtworkRenamed = { [weak self] name in
            guard let self = self, let dir = self.artworkDirectory else { return }
            GalleryViewController.store.rename(dir: dir, name: name)
        }
        tools.install(in: view)

        colourPanel.onChange = { [weak self] r, g, b in
            guard let self = self else { return }
            self.session?.setColor(r: r, g: g, b: b)
            self.updateColorDot(r: r, g: g, b: b)
        }
        canvas.onCommands = { [weak self] commands in
            guard let self = self, let session = self.session else { return }
            for command in commands {
                switch command {
                case .undo: _ = session.undo()
                case .redo: _ = session.redo()
                case .fit: session.fitView()
                case .toggleBars: self.toggleBars()
                default: break
                }
            }
        }
    }

    // MARK: - Layout

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.bounds.width, h = view.bounds.height
        guard w > 0, h > 0 else { return }

        canvas.frame = view.bounds
        topBar.frame = CGRect(x: 0, y: 0, width: w, height: Metric.barHeight)

        // Pc.barGaps(1024) is (tool: 26, action: 14); a narrow screen tightens it, as the app does
        let room = w - Metric.barMargin * 2
        let actionGap: CGFloat = room < 435 ? 4 : 14
        let toolGap: CGFloat = room < 435 ? 2 : (room < 530 ? 8 : (room < 625 ? 26 : (room < 730 ? 8 : 26)))

        galleryLabel.frame = CGRect(x: Metric.barMargin, y: 0,
                                    width: Metric.galleryWidth, height: Metric.barHeight)
        var x = Metric.barMargin + Metric.galleryWidth + actionGap
        for button in actionButtons {
            button.frame = CGRect(x: x, y: (Metric.barHeight - Metric.buttonHeight) / 2,
                                  width: Metric.buttonWidth, height: Metric.buttonHeight)
            x += Metric.buttonWidth + actionGap
        }

        var right = w - Metric.barMargin
        for button in toolButtons {
            right -= Metric.buttonWidth
            button.frame = CGRect(x: right, y: (Metric.barHeight - Metric.buttonHeight) / 2,
                                  width: Metric.buttonWidth, height: Metric.buttonHeight)
            right -= toolGap
        }
        colorButton.frame = CGRect(x: right + (Metric.buttonWidth - Metric.colorDot) / 2,
                                   y: (Metric.barHeight - Metric.colorDot) / 2,
                                   width: Metric.colorDot, height: Metric.colorDot)

        // the side bar: its own height, centred in what the bar leaves
        let sideTop = Metric.barHeight + (h - Metric.barHeight - SideBarView.height) / 2
        sideBar.frame = CGRect(x: 0, y: max(Metric.barHeight, sideTop),
                               width: SideBarView.width, height: SideBarView.height)

        // the panel: 12 in from the bar and the right edge, as tall as its layers
        layersPanel.frame = CGRect(x: w - Metric.panelGap - Metric.panelWidth,
                                   y: Metric.barHeight + Metric.panelGap,
                                   width: Metric.panelWidth, height: layersPanel.heightThatFits())

        session?.setFitInsets(left: Float(SideBarView.width), top: Float(Metric.barHeight),
                              right: 0, bottom: 0)

        if !brushPanel.isHidden {
            let width = min(440, w - 16)
            let height = min(560, h - Metric.barHeight - 68)
            brushPanel.frame = CGRect(x: max(8, w - width - 8), y: Metric.barHeight + Metric.panelGap,
                                      width: width, height: height)
        }
        if !colourPanel.isHidden {
            let width = min(ColourPanelView.panelWidth, w - 16)
            let height = min(ColourPanelView.panelHeight, h - Metric.barHeight - 68)
            colourPanel.frame = CGRect(x: max(8, w - width - 8), y: Metric.barHeight + Metric.panelGap,
                                       width: width, height: height)
        }
        tools.layoutPanel(in: view.bounds, top: Metric.barHeight)
    }

    // MARK: - Actions

    private func hidePanels() {
        brushPanel.isHidden = true
        colourPanel.isHidden = true
        layersPanel.isHidden = true
        toolButtons[3].isSelected = false
    }

    private func refreshToolButtons() {
        for (i, button) in toolButtons.enumerated() where i < 3 {
            button.isSelected = (i == 0 && tool == .paint) || (i == 1 && tool == .smudge) || (i == 2 && tool == .erase)
        }
    }

    private func pickTool(_ kind: ToolKind) {
        tools.finishCurrent(commit: true)
        tool = kind
        session?.setTool(tool: kind)
        refreshToolButtons()
    }

    @objc private func actionsTapped() {
        hidePanels()
        tools.toggleActions()
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

    @objc private func adjustTapped() {
        hidePanels()
        tools.toggleAdjustMenu()
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

    @objc private func selectionTapped() {
        hidePanels()
        tools.toggleSelection()
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

    @objc private func transformTapped() {
        hidePanels()
        tools.toggleTransform()
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

    @objc private func brushTapped() {
        tools.finishCurrent(commit: true)
        pickTool(.paint)
        if brushPanel.isHidden, let session = session {
            hidePanels()
            brushPanel.show(session: session)
            brushPanel.isHidden = false
        } else {
            brushPanel.isHidden = true
        }
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

    @objc private func smudgeTapped() {
        hidePanels()
        pickTool(.smudge)
    }

    @objc private func eraseTapped() {
        hidePanels()
        pickTool(.erase)
    }

    @objc private func layersTapped() {
        tools.finishCurrent(commit: true)
        if layersPanel.isHidden {
            hidePanels()
            layersPanel.isHidden = false
            toolButtons[3].isSelected = true
        } else {
            layersPanel.isHidden = true
            toolButtons[3].isSelected = false
        }
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

    @objc private func colourTapped() {
        tools.finishCurrent(commit: true)
        if colourPanel.isHidden {
            hidePanels()
            if let colour = session?.color() {
                colourPanel.setRGB(colour)
            }
            colourPanel.isHidden = false
        } else {
            colourPanel.isHidden = true
        }
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

    private func updateColorDot(r: Float, g: Float, b: Float) {
        colorButton.backgroundColor = UIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: 1)
        colorButton.layer.borderWidth = max(r, max(g, b)) < 0.35 ? 1 : 0
    }

    private func toggleBars() {
        barsHidden = !barsHidden
        topBar.isHidden = barsHidden
        sideBar.isHidden = barsHidden
        if barsHidden {
            hidePanels()
        }
    }

    /// Back to the gallery: the artwork is saved first, as the iPad app saves it when left, and the
    /// gallery reads its thumbnail again as it comes back.
    @objc private func galleryTapped() {
        tools.finishCurrent(commit: true)
        guard let session = session, let dir = artworkDirectory else {
            dismiss(animated: false, completion: nil)
            return
        }
        _ = session.keepBrushChoices(dir: CanvasViewController.brushesDir)
        canvas.detach(session: session)
        let spinner: UIActivityIndicatorView
        if #available(iOS 13.0, *) {
            spinner = UIActivityIndicatorView(style: .large)
        } else {
            spinner = UIActivityIndicatorView(style: .whiteLarge)
        }
        spinner.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        spinner.startAnimating()
        view.addSubview(spinner)
        DispatchQueue.global(qos: .userInitiated).async {
            try? session.save(dir: dir)
            DispatchQueue.main.async { [weak self] in
                spinner.removeFromSuperview()
                self?.dismiss(animated: false, completion: nil)
            }
        }
    }

    @objc private func notYet() {
        let alert = UIAlertController(title: nil, message: "Not in this build yet.",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default, handler: nil))
        present(alert, animated: true, completion: nil)
    }
}

/// A top bar button: a 44 × 38 frame, an action's glyph over a 32-point disc, a tool's at 44.
/// (Chrome.swift: `ActionButton`, `ToolButton`.)
final class BarButton: UIControl {

    enum Style { case action, tool }

    private let glyph: PcIconView
    private let disc = UIView(frame: .zero)
    private let style: Style
    private let glyphSize: CGFloat

    override var isSelected: Bool {
        didSet { applyTint() }
    }

    init(icon: PcIconData.Icon, style: Style, glyph side: CGFloat, selected: Bool) {
        self.style = style
        self.glyphSize = side
        self.glyph = PcIconView(icon: icon,
                                tint: selected ? CanvasViewController.accentColor
                                               : (style == .action ? CanvasViewController.actionGlyphColor
                                                                   : CanvasViewController.barGlyphColor))
        super.init(frame: .zero)

        if style == .action {
            disc.backgroundColor = CanvasViewController.discColor
            disc.layer.cornerRadius = 16
            disc.isUserInteractionEnabled = false
            addSubview(disc)
        }
        addSubview(glyph)
        isSelected = selected
    }

    required init?(coder: NSCoder) { return nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        disc.frame = CGRect(x: (bounds.width - 32) / 2, y: (bounds.height - 32) / 2, width: 32, height: 32)
        let side = glyphSize
        glyph.frame = CGRect(x: (bounds.width - side) / 2, y: (bounds.height - side) / 2,
                             width: side, height: side)
    }

    private func applyTint() {
        if style == .action {
            disc.backgroundColor = isSelected ? CanvasViewController.accentColor
                                              : CanvasViewController.discColor
            glyph.tint = isSelected ? .white : CanvasViewController.actionGlyphColor
        } else {
            glyph.tint = isSelected ? CanvasViewController.accentColor
                                    : CanvasViewController.barGlyphColor
        }
    }
}

extension CanvasViewController {
    static let accentColor = UIColor(red: 0, green: 0.463, blue: 0.992, alpha: 1)
    static let discColor = UIColor(red: 0.078, green: 0.078, blue: 0.078, alpha: 1)
    static let actionGlyphColor = UIColor(red: 0.588, green: 0.588, blue: 0.588, alpha: 1)
    static let barGlyphColor = UIColor(red: 0.78, green: 0.78, blue: 0.78, alpha: 1)
}
