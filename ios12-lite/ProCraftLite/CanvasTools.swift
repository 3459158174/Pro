import UIKit
import CoreGraphics

/// Everything the top bar's action buttons open: the operations list, the adjustment panels, the
/// selection and transform tools, Crop & Resize, text, the brush studio, animation frames and
/// exporting. Each one drives the same Rust core the original app drives; this file is the UIKit
/// translation of those panels for iOS 12.
final class CanvasTools: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {

    // MARK: - State

    private enum PanelKind {
        case none, actions, adjustMenu, adjust, selection, transform, crop, export, studio, animation
    }

    private enum CanvasMode {
        case idle, selecting, transforming, cropping
    }

    weak var host: UIViewController?
    weak var canvasView: CanvasView?
    let panel = OverlayPanel(frame: .zero)

    var onLayersChanged: (() -> Void)?
    var onBrushesChanged: (() -> Void)?
    var onArtworkRenamed: ((String) -> Void)?

    private var session: CanvasSession?
    private var kind: PanelKind = .none
    private var mode: CanvasMode = .idle

    private var activeAdjustment: Adjustment?
    private var clipboardLayer: ThumbnailImage?
    private var pendingInsert = false
    private var playTimer: Timer?
    private var playIndex: UInt32 = 0
    private var isPlaying = false
    private var gradientLibrary: Gradients?
    private var savedSelectionShown: UInt32 = 0

    /// The studio's sliders: the keys drawn, in order.
    private let studioKeys: [String] = [
        "spacing", "spacing_jitter", "jitter_lateral", "jitter_linear", "falloff",
        "streamline", "streamline_pressure", "stabilization", "motion_filtering",
        "pen_taper_size", "pen_taper_opacity", "touch_taper_size", "touch_taper_opacity",
        "pressure_size", "pressure_flow", "pressure_opacity", "tilt_opacity",
        "roll_size", "max_size", "min_size", "max_opacity", "min_opacity",
        "flow", "wet_edges", "burnt_edges", "wet_dilution", "wet_charge", "wet_pull",
        "stamp_hue", "stamp_saturation", "stamp_lightness",
        "speed_size", "speed_opacity", "jitter_size", "jitter_opacity",
        "grain_scale", "grain_depth", "smudge_pull", "orient_to_screen",
    ]

    // MARK: - Set-up

    override init() {
        super.init()
    }

    /// The model installs the panel in its view and calls this once the artwork is ready.
    func install(in view: UIView) {
        panel.isHidden = true
        panel.onClose = { [weak self] in self?.finishCurrent(commit: true) }
        view.addSubview(panel)
    }

    func bind(session: CanvasSession) {
        self.session = session
        // the gradient library Gradient Map maps by
        if gradientLibrary == nil {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            let dir = support.appendingPathComponent("gradients")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let library = Gradients.open(path: dir.appendingPathComponent("gradients.json").path)
            gradientLibrary = library
            session.useGradients(gradients: library)
        } else if let library = gradientLibrary {
            session.useGradients(gradients: library)
        }
    }

    func layoutPanel(in bounds: CGRect, top: CGFloat) {
        let width = min(392, bounds.width - 16)
        let height = min(700, max(240, bounds.height - top - 22))
        panel.frame = CGRect(x: bounds.width - width - 8, y: top + 8, width: width, height: height)
    }

    // MARK: - Panel plumbing

    private func openPanel(title: String, kind next: PanelKind) {
        panel.reset(title: title)
        panel.isHidden = false
        kind = next
        onLayersChanged?()
    }

    /// Leaves whatever panel or touch mode is open. `commit` keeps edits (applies a transform or
    /// crop, ends an adjustment), otherwise they are put back.
    func finishCurrent(commit: Bool) {
        guard kind != .none || mode != .idle else {
            panel.isHidden = true
            return
        }
        switch kind {
        case .adjust:
            session?.adjustmentEnd(commit: commit)
        case .transform:
            session?.transformEnd(commit: commit)
        case .crop:
            _ = session?.cropEnd(keep: commit)
        case .studio:
            session?.studioEnd(keep: commit)
            onBrushesChanged?()
        case .selection:
            break
        default:
            break
        }
        if isPlaying { stopPlayback() }
        activeAdjustment = nil
        mode = .idle
        session?.setTouchSelecting(how: nil)
        session?.setTouchTransforming(transforming: nil)
        session?.setTouchCropping(cropping: false)
        panel.isHidden = true
        kind = .none
        onLayersChanged?()
    }

    /// Called when a brush tool is picked: any interactive tool lets go (keeping what it did).
    func endInteractiveTools() {
        if kind == .adjust || kind == .transform || kind == .crop || kind == .selection || kind == .studio || kind == .animation {
            finishCurrent(commit: true)
        }
    }

    // MARK: - Small helpers

    private func alert(_ title: String, _ message: String) {
        let controller = UIAlertController(title: title, message: message, preferredStyle: .alert)
        controller.addAction(UIAlertAction(title: "OK", style: .default, handler: nil))
        host?.present(controller, animated: true, completion: nil)
    }

    private func prompt(title: String, message: String?, text: String, action: String,
                        onCommit: @escaping (String) -> Void) {
        let controller = UIAlertController(title: title, message: message, preferredStyle: .alert)
        controller.addTextField { field in
            field.text = text
            field.clearButtonMode = .whileEditing
            field.autocapitalizationType = .none
        }
        controller.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
        controller.addAction(UIAlertAction(title: action, style: .default) { [weak controller] _ in
            onCommit(controller?.textFields?.first?.text ?? text)
        })
        host?.present(controller, animated: true, completion: nil)
    }

    private func currentLayer() -> LayerInfo? {
        return session?.layers().first(where: { $0.current })
    }

    private func blockedMessage(_ blocked: Blocked?) -> String {
        guard let blocked = blocked else { return "The current layer can't take this." }
        switch blocked {
        case .locked: return "The current layer is locked."
        case .hidden: return "The current layer is hidden."
        case .emptyGroup: return "The current layer is an empty group."
        case .meshHidden: return "The mesh is hidden."
        case .meshLocked: return "The mesh is locked."
        case .groupHidden: return "The group is hidden."
        case .group: return "A group is selected. Pick a layer inside it."
        case .several: return "Several layers are selected. Pick one."
        case .alphaLocked: return "The layer's alpha is locked."
        default: return "The current layer can't take this."
        }
    }

    private func refreshLayers() {
        onLayersChanged?()
    }

    // MARK: - Top-bar toggles

    func toggleActions() {
        if kind == .actions { finishCurrent(commit: true) } else { openActions() }
    }

    func toggleAdjustMenu() {
        if kind == .adjustMenu || kind == .adjust { finishCurrent(commit: true) } else { openAdjustMenu() }
    }

    func toggleSelection() {
        if kind == .selection { finishCurrent(commit: true) } else { openSelection() }
    }

    func toggleTransform() {
        if kind == .transform { finishCurrent(commit: true) } else { openTransform() }
    }

    // MARK: - Wrench: operations

    @objc func openActions() {
        finishCurrent(commit: true)
        guard let session = session else { return }
        let p = panel
        openPanel(title: "Actions", kind: .actions)

        let layerItems: [(String, () -> Void)] = [
            ("Clear Layer", { [weak self] in
                guard let self = self, let session = self.session else { return }
                session.clearLayer()
                self.refreshLayers()
            }),
            ("Fill Layer", { [weak self] in
                guard let self = self, let session = self.session, let layer = self.currentLayer() else { return }
                _ = session.fillLayer(id: layer.id)
                self.refreshLayers()
            }),
            ("Invert Layer", { [weak self] in
                guard let self = self, let session = self.session, let layer = self.currentLayer() else { return }
                _ = session.invertLayer(id: layer.id)
                self.refreshLayers()
            }),
            ("Flip Horizontal", { [weak self] in
                self?.session?.flipCanvas(horizontal: true)
                self?.refreshLayers()
            }),
            ("Flip Vertical", { [weak self] in
                self?.session?.flipCanvas(horizontal: false)
                self?.refreshLayers()
            }),
        ]
        p.addButtons(layerItems)

        p.addLabel("Copy & paste", size: 12)
        p.addButtons([
            ("Copy Layer", { [weak self] in
                guard let self = self, let session = self.session else { return }
                self.clipboardLayer = session.copyLayer()
                if let thumb = self.clipboardLayer, let image = PcImage.ui(from: thumb) {
                    UIPasteboard.general.image = image
                }
            }),
            ("Cut Layer", { [weak self] in
                guard let self = self, let session = self.session else { return }
                self.clipboardLayer = session.cutLayer()
                if let thumb = self.clipboardLayer, let image = PcImage.ui(from: thumb) {
                    UIPasteboard.general.image = image
                }
                self.refreshLayers()
            }),
            ("Paste", { [weak self] in
                guard let self = self, let session = self.session else { return }
                if let thumb = self.clipboardLayer {
                    _ = session.paste(image: thumb)
                } else if let image = UIPasteboard.general.image, let thumb = PcImage.straight(from: image) {
                    _ = session.paste(image: thumb)
                } else {
                    self.alert("Nothing to paste", "Copy a layer or put a picture on the pasteboard first.")
                }
                self.refreshLayers()
            }),
            ("Copy Canvas", { [weak self] in
                guard let self = self, let session = self.session, let thumb = session.copyCanvas() else { return }
                self.clipboardLayer = thumb
                if let image = PcImage.ui(from: thumb) { UIPasteboard.general.image = image }
            }),
        ])

        p.addLabel("Pictures & files", size: 12)
        p.addButtons([
            ("Import Image", { [weak self] in self?.pickPhoto(insert: true) }),
            ("Save to Photos", { [weak self] in self?.saveToPhotos() }),
            ("Export / Share", { [weak self] in self?.openExport() }),
            ("Rename Artwork", { [weak self] in
                guard let self = self else { return }
                let current = self.session?.name() ?? "Untitled"
                self.prompt(title: "Rename Artwork", message: nil, text: current, action: "Rename") { [weak self] name in
                    guard let self = self, let session = self.session, !name.isEmpty else { return }
                    _ = session.setName(name: name)
                    self.onArtworkRenamed?(name)
                }
            }),
        ])

        p.addLabel("Canvas & tools", size: 12)
        p.addButtons([
            ("Crop & Resize", { [weak self] in self?.beginCrop() }),
            ("Add Text", { [weak self] in self?.addText() }),
            ("Animation", { [weak self] in self?.openAnimation() }),
            ("Brush Studio", { [weak self] in self?.openStudio() }),
            ("Image Info", { [weak self] in
                guard let self = self, let session = self.session else { return }
                let info = session.info()
                let art = session.artworkInfo()
                self.alert("Artwork", "\(session.name())\n\(info.width) × \(info.height) px\n\(Int(info.dpi)) dpi\nStrokes: \(art.strokes)\nAuthor: \(art.author.isEmpty ? "—" : art.author)")
            }),
            ("Clear Selection", { [weak self] in
                guard let self = self, let session = self.session else { return }
                session.selectNone()
                self.alert("Selection", "Selection cleared.")
            }),
        ])

        p.addSpacer(4)
        p.addButton("Close", accent: false) { [weak self] in self?.finishCurrent(commit: true) }
    }

    // MARK: - Import / save / export

    private func pickPhoto(insert: Bool) {
        guard UIImagePickerController.isSourceTypeAvailable(.photoLibrary) else {
            alert("Photos unavailable", "This device has no photo library to pick from.")
            return
        }
        pendingInsert = insert
        let picker = UIImagePickerController()
        picker.sourceType = .photoLibrary
        picker.allowsEditing = false
        picker.delegate = self
        host?.present(picker, animated: true, completion: nil)
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true, completion: nil)
    }

    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        let image = info[.originalImage] as? UIImage
        picker.dismiss(animated: true) { [weak self] in
            guard let self = self, let session = self.session, let image = image,
                  let thumb = PcImage.straight(from: image) else {
                self?.alert("Couldn't import", "That image couldn't be read.")
                return
            }
            if self.pendingInsert {
                _ = session.insertImage(image: thumb, private: false)
            } else {
                _ = session.paste(image: thumb)
            }
            self.refreshLayers()
        }
    }

    private func saveToPhotos() {
        guard let session = session else { return }
        let path = NSTemporaryDirectory() + "ProCraft-export-\(Int(Date().timeIntervalSince1970)).png"
        let savedSelector = #selector(photoSaved(_:didFinishSavingWithError:contextInfo:))
        setBusy(true)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                try session.exportPng(path: path)
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.setBusy(false)
                    guard let image = UIImage(contentsOfFile: path) else {
                        self.alert("Save failed", "The exported picture couldn't be read.")
                        return
                    }
                    UIImageWriteToSavedPhotosAlbum(image, self, savedSelector, nil)
                }
            } catch {
                DispatchQueue.main.async {
                    self?.setBusy(false)
                    self?.alert("Save failed", "\(error)")
                }
            }
        }
    }

    @objc private func photoSaved(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer?) {
        if let error = error {
            alert("Save failed", error.localizedDescription)
        }
    }

    private func setBusy(_ busy: Bool) {
        guard let host = host else { return }
        if busy {
            if host.view.viewWithTag(0x9C0DE) != nil { return }
            let spinner: UIActivityIndicatorView
            if #available(iOS 13.0, *) {
                spinner = UIActivityIndicatorView(style: .large)
            } else {
                spinner = UIActivityIndicatorView(style: .whiteLarge)
            }
            spinner.tag = 0x9C0DE
            spinner.center = CGPoint(x: host.view.bounds.midX, y: host.view.bounds.midY)
            spinner.startAnimating()
            host.view.addSubview(spinner)
        } else {
            host.view.viewWithTag(0x9C0DE)?.removeFromSuperview()
        }
    }

    private enum ExportKind {
        case png, jpeg, psd, tiff, pdf, svg, gif, apng, package
    }

    private func export(_ exportKind: ExportKind) {
        guard let session = session else { return }
        let stamp = Int(Date().timeIntervalSince1970)
        var name = "ProCraft-\(stamp)"
        var ext = "png"
        switch exportKind {
        case .png: ext = "png"
        case .jpeg: ext = "jpg"
        case .psd: ext = "psd"
        case .tiff: ext = "tif"
        case .pdf: ext = "pdf"
        case .svg: ext = "svg"
        case .gif: ext = "gif"
        case .apng: ext = "apng"
        case .package: ext = "procraft"; name = "ProCraft-\(stamp).package"
        }
        let path = NSTemporaryDirectory() + (exportKind == .package ? "\(name)" : "\(name).\(ext)")
        let fps = Float(session.animationSettings()?.fps ?? 12)
        setBusy(true)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var failure: String?
            do {
                switch exportKind {
                case .png: try session.exportPng(path: path)
                case .jpeg: try session.exportJpeg(path: path)
                case .psd: try session.exportPsd(path: path)
                case .tiff: try session.exportTiff(path: path)
                case .pdf: try session.exportPdf(path: path, layers: false, quality: 92)
                case .svg: try session.exportSvg(path: path)
                case .gif:
                    try session.exportGif(path: path, maxSide: 0, fps: fps, dither: true,
                                          perFramePalette: false, transparent: false)
                case .apng:
                    try session.exportApng(path: path, maxSide: 0, fps: fps, transparent: false)
                case .package:
                    try session.exportPackage(path: path, seed: 1, timeLapse: nil)
                }
            } catch {
                failure = "\(error)"
            }
            DispatchQueue.main.async {
                self?.setBusy(false)
                if let failure = failure {
                    self?.alert("Export failed", failure)
                } else if let host = self?.host, FileManager.default.fileExists(atPath: path) {
                    PcShare.present([URL(fileURLWithPath: path)], from: host, source: self?.panel)
                } else {
                    self?.alert("Export failed", "The file was not written.")
                }
            }
        }
    }

    @objc func openExport() {
        finishCurrent(commit: true)
        guard session != nil else { return }
        let p = panel
        openPanel(title: "Export & Share", kind: .export)
        p.addLabel("The picture, at full size, in the format you pick. Animation formats use every frame.", size: 13)
        p.addButtons([
            ("PNG", { [weak self] in self?.export(.png) }),
            ("JPEG", { [weak self] in self?.export(.jpeg) }),
            ("Layered PSD", { [weak self] in self?.export(.psd) }),
            ("TIFF", { [weak self] in self?.export(.tiff) }),
            ("PDF", { [weak self] in self?.export(.pdf) }),
            ("SVG (plugin art)", { [weak self] in self?.export(.svg) }),
            ("Animated GIF", { [weak self] in self?.export(.gif) }),
            ("Animated PNG", { [weak self] in self?.export(.apng) }),
            ("ProCraft Package", { [weak self] in self?.export(.package) }),
        ])
        p.addSpacer(4)
        p.addButton("Back to Actions", accent: false) { [weak self] in self?.openActions() }
    }

    // MARK: - Adjustments

    @objc func openAdjustMenu() {
        finishCurrent(commit: true)
        guard session != nil else { return }
        let p = panel
        openPanel(title: "Adjustments", kind: .adjustMenu)
        p.addLabel("Pick an adjustment; it opens on the current layer with sliders and Apply / Cancel.", size: 13)
        let items: [(String, Adjustment)] = [
            ("Hue / Sat / Bright", .hsb), ("Color Balance", .colorBalance),
            ("Curves", .curves), ("Gradient Map", .gradientMap),
            ("Gaussian Blur", .gaussianBlur), ("Motion Blur", .motionBlur),
            ("Perspective Blur", .perspectiveBlur), ("Noise", .noise),
            ("Sharpen", .sharpen), ("Bloom", .bloom),
            ("Glitch", .glitch), ("Halftone", .halftone),
            ("Chromatic Ab.", .chromaticAberration), ("Liquify", .liquify),
            ("Clone", .clone),
        ]
        p.addButtons(items.map { item -> (String, () -> Void) in
            return (item.0, { [weak self] in self?.beginAdjustment(item.1) })
        })
        p.addButton("Close", accent: false) { [weak self] in self?.finishCurrent(commit: true) }
    }

    private func beginAdjustment(_ adjustment: Adjustment) {
        guard let session = session else { return }
        if kind == .adjust {
            session.adjustmentEnd(commit: true)
            activeAdjustment = nil
        }
        guard session.adjustmentStart(adjustment: adjustment) else {
            alert("Can't adjust", blockedMessage(session.whyNotAdjusted(adjustment: adjustment)))
            return
        }
        activeAdjustment = adjustment
        buildAdjustmentPanel(adjustment)
    }

    private func buildAdjustmentPanel(_ adjustment: Adjustment) {
        guard let session = session else { return }
        let shown = session.adjustmentShown()
        let p = panel
        openPanel(title: adjustmentTitle(adjustment), kind: .adjust)

        func amountSlider(initial: Float) -> PanelSlider {
            var value = initial
            return p.addSlider("Amount", value: value, range: 0...1) { v in
                let delta = v - value
                value = v
                session.adjustmentAmountBy(step: delta)
            }
        }

        switch adjustment {
        case .hsb:
            var values = shown.hsb
            while values.count < 3 { values.append(0.5) }
            p.addSlider("Hue", value: values[0], range: 0...1) { v in
                values[0] = v
                session.adjustmentHsb(hue: values[0], saturation: values[1], brightness: values[2])
            }
            p.addSlider("Saturation", value: values[1], range: 0...1) { v in
                values[1] = v
                session.adjustmentHsb(hue: values[0], saturation: values[1], brightness: values[2])
            }
            p.addSlider("Brightness", value: values[2], range: 0...1) { v in
                values[2] = v
                session.adjustmentHsb(hue: values[0], saturation: values[1], brightness: values[2])
            }
            p.addLabel("0.5 is unchanged.", size: 12)

        case .colorBalance:
            var values = shown.balance
            while values.count < 9 { values.append(0.5) }
            var tone = Int(min(max(shown.balanceTone, 0), 2))
            p.addSegment(["Shadows", "Midtones", "Highlights"], selected: tone) { index in
                tone = index
                session.adjustmentBalanceTone(tone: UInt32(index))
                for k in 0..<3 { self.balanceSliders[k].value = values[tone * 3 + k] }
            }
            let r = p.addSlider("Red", value: values[tone * 3], range: 0...1) { v in
                values[tone * 3] = v
                session.adjustmentBalance(k: 0, value: v)
            }
            let g = p.addSlider("Green", value: values[tone * 3 + 1], range: 0...1) { v in
                values[tone * 3 + 1] = v
                session.adjustmentBalance(k: 1, value: v)
            }
            let b = p.addSlider("Blue", value: values[tone * 3 + 2], range: 0...1) { v in
                values[tone * 3 + 2] = v
                session.adjustmentBalance(k: 2, value: v)
            }
            balanceSliders = [r, g, b]

        case .curves:
            var channel = Int(min(max(shown.curveChannel, 0), 3))
            let graph = CurveEditorView(frame: .zero)
            graph.backgroundColor = UIColor(white: 0.14, alpha: 1)
            graph.layer.cornerRadius = 12
            graph.clipsToBounds = true
            func reloadCurve() {
                guard let shownNow = self.session?.adjustmentShown() else { return }
                if channel < shownNow.curves.count {
                    let flat = shownNow.curves[channel]
                    var pts: [(CGFloat, CGFloat)] = []
                    var i = 0
                    while i + 1 < flat.count {
                        pts.append((CGFloat(flat[i]), CGFloat(flat[i + 1])))
                        i += 2
                    }
                    graph.points = pts
                } else {
                    graph.points = [(0, 0), (1, 1)]
                }
            }
            reloadCurve()
            graph.onAdd = { x, y in
                _ = session.adjustmentCurveAdd(x: Float(x), y: Float(y))
                reloadCurve()
            }
            graph.onMove = { index, x, y in
                session.adjustmentCurveMove(index: UInt32(index), x: Float(x), y: Float(y))
                reloadCurve()
            }
            graph.onDelete = { index in
                session.adjustmentCurveDelete(index: UInt32(index))
                reloadCurve()
            }
            p.addSegment(["All", "Red", "Green", "Blue"], selected: channel) { index in
                channel = index
                session.adjustmentCurveChannel(channel: UInt32(index))
                reloadCurve()
            }
            p.addCustom(graph, height: 196)
            p.addLabel("Tap empty graph to add a point, drag points to bend, double-tap a point to remove it.", size: 12)

        case .gradientMap:
            var index = Int(shown.gradient)
            let titles = (gradientLibrary?.list() ?? []).map { $0.name }
            let label = p.addLabel("Gradient: \(titles.isEmpty ? "built-in" : titles[min(index, titles.count - 1)])", size: 14, colour: .white)
            p.addButtons([
                ("Previous Gradient", {
                    index = max(0, index - 1)
                    session.adjustmentGradient(index: UInt32(index))
                    label.text = "Gradient: \(titles.isEmpty ? "built-in" : titles[min(index, max(titles.count - 1, 0))])"
                }),
                ("Next Gradient", {
                    index = min(max(titles.count - 1, 0), index + 1)
                    session.adjustmentGradient(index: UInt32(index))
                    label.text = "Gradient: \(titles.isEmpty ? "built-in" : titles[min(index, max(titles.count - 1, 0))])"
                }),
            ])
            amountSlider(initial: shown.amount)

        case .gaussianBlur, .sharpen:
            amountSlider(initial: shown.amount)

        case .motionBlur:
            var amount = shown.amount
            var direction = 0
            p.addSegment(["Horizontal", "Vertical"], selected: 0) { index in
                direction = index
                _ = amount
            }
            p.addSlider("Length", value: amount, range: 0...1) { v in
                amount = v
                let reach = Float(420) * Float(UIScreen.main.scale)
                if direction == 0 {
                    session.adjustmentMotion(dx: v * reach, dy: 0)
                } else {
                    session.adjustmentMotion(dx: 0, dy: v * reach)
                }
            }
            p.addLabel("A drag across the picture sets the direction in the original app; here the slider sets it.", size: 12)

        case .perspectiveBlur:
            let kinds: [PerspectiveKind] = [.positional, .directional]
            let initial = kinds.firstIndex(of: shown.perspectiveKind) ?? 0
            p.addSegment(["All Round", "Towards Arrow"], selected: initial) { index in
                session.adjustmentPerspectiveKind(kind: kinds[max(0, min(index, 1))])
            }
            amountSlider(initial: shown.amount)

        case .noise:
            amountSlider(initial: shown.amount)
            let kinds: [NoiseKind] = [.clouds, .billows, .ridges]
            var kindIndex = kinds.firstIndex(of: shown.noiseKind) ?? 0
            p.addSegment(["Clouds", "Billows", "Ridges"], selected: kindIndex) { index in
                kindIndex = index
                session.adjustmentNoiseKind(kind: kinds[index])
            }
            var values = shown.noise
            while values.count < 3 { values.append(0.5) }
            let names = ["Scale", "Octaves", "Turbulence"]
            for (i, name) in names.enumerated() {
                p.addSlider(name, value: values[i], range: 0...1) { v in
                    values[i] = v
                    session.adjustmentNoiseValue(index: UInt32(i), value: v)
                }
            }
            var multi = shown.noiseMulti
            var added = shown.noiseAdded
            p.addSwitch("One noise for all channels", on: !multi) { on in
                multi = !on
                session.adjustmentNoiseWays(multi: multi, added: added)
            }
            p.addSwitch("Added to the layer", on: added) { on in
                added = on
                session.adjustmentNoiseWays(multi: multi, added: added)
            }

        case .bloom:
            amountSlider(initial: shown.amount)
            var values = shown.bloom
            while values.count < 3 { values.append(0.5) }
            let names = ["Transition", "Size", "Burn"]
            for (i, name) in names.enumerated() {
                p.addSlider(name, value: values[i], range: 0...1) { v in
                    values[i] = v
                    session.adjustmentBloomValue(index: UInt32(i), value: v)
                }
            }

        case .halftone:
            amountSlider(initial: shown.amount)
            let kinds: [HalftoneKind] = [.fullColor, .screenPrint, .newspaper]
            let index = kinds.firstIndex(of: shown.halftoneKind) ?? 0
            p.addSegment(["Full Colour", "Screen Print", "Newspaper"], selected: index) { i in
                session.adjustmentHalftoneKind(kind: kinds[max(0, min(i, 2))])
            }

        case .chromaticAberration:
            amountSlider(initial: shown.amount)
            let kinds: [ChromaticKind] = [.perspective, .displace]
            let index = kinds.firstIndex(of: shown.chromaKind) ?? 0
            p.addSegment(["Perspective", "Displace"], selected: index) { i in
                session.adjustmentChromaKind(kind: kinds[max(0, min(i, 1))])
            }
            var values = shown.chroma
            while values.count < 2 { values.append(0.5) }
            p.addSlider("Strength", value: values[0], range: 0...1) { v in
                values[0] = v
                session.adjustmentChromaValue(index: 0, value: v)
            }
            p.addSlider("Falloff", value: values[1], range: 0...1) { v in
                values[1] = v
                session.adjustmentChromaValue(index: 1, value: v)
            }

        case .glitch:
            amountSlider(initial: shown.amount)
            let kinds: [GlitchKind] = [.artifact, .wave, .signal, .diverge]
            let index = kinds.firstIndex(of: shown.glitchKind) ?? 0
            p.addSegment(["Artifact", "Wave", "Signal", "Diverge"], selected: index) { [weak self] i in
                guard let self = self else { return }
                session.adjustmentGlitchKind(kind: kinds[max(0, min(i, 3))])
                self.buildAdjustmentPanel(.glitch)
            }
            var values = shown.glitch
            if values.isEmpty { values = [0.5] }
            for i in 0..<values.count {
                let low: Float = (values[i] < 0 ? -1 : 0)
                let slider = p.addSlider("Value \(i + 1)", value: values[i], range: low...1) { v in
                    values[i] = v
                    session.adjustmentGlitchValue(index: UInt32(i), value: v)
                }
                _ = slider
            }

        case .liquify:
            let kinds: [LiquifyKind] = [.push, .twirlRight, .twirlLeft, .pinch, .expand, .crystals, .edge, .reconstruct]
            let names = ["Push", "Twirl Right", "Twirl Left", "Pinch", "Expand", "Crystals", "Edge", "Reconstruct"]
            let kindIndex = kinds.firstIndex(of: shown.liquifyKind) ?? 0
            p.addSegment(names.filter { $0 == "Push" || $0 == "Twirl Right" || $0 == "Twirl Left" || $0 == "Pinch" },
                         selected: min(kindIndex, 3)) { i in
                if i < kinds.count { session.adjustmentLiquifyKind(kind: kinds[i]) }
            }
            p.addButtons([
                ("Expand", { session.adjustmentLiquifyKind(kind: .expand) }),
                ("Crystals", { session.adjustmentLiquifyKind(kind: .crystals) }),
            ])
            p.addLabel("Drag on the canvas to liquify. How much shows:", size: 12)
            p.addSlider("Amount", value: shown.liquifyAmount, range: 0...1) { v in
                session.adjustmentLiquifyAmount(amount: v)
            }
            let valueNames = ["Size", "Pressure", "Distortion", "Momentum"]
            var values = shown.liquify
            while values.count < 4 { values.append(0.5) }
            for i in 0..<4 {
                p.addSlider(valueNames[i], value: values[i], range: 0...1) { v in
                    values[i] = v
                    session.adjustmentLiquifyValue(index: UInt32(i), value: v)
                }
            }
            p.addButton("Reset Liquify", accent: false) {
                session.adjustmentLiquifyReset()
                self.buildAdjustmentPanel(.liquify)
            }

        case .clone:
            amountSlider(initial: shown.amount)
            p.addLabel("Drag on the picture to clone from the source puck. Drag the puck to move where it copies from.", size: 12)

        case .plugin:
            p.addLabel("Plugin filters are not installed in this build.", size: 13)

        default:
            amountSlider(initial: shown.amount)
        }

        p.addSpacer(2)
        var originalShown = shown.preview
        p.addSwitch("Show original", on: originalShown) { on in
            originalShown = on
            session.adjustmentPreview(original: on)
        }
        p.addButtons([
            ("Apply", { [weak self] in
                session.adjustmentApply()
                self?.refreshLayers()
            }),
            ("Undo", { [weak self] in
                guard let self = self else { return }
                session.adjustmentUndo()
                self.buildAdjustmentPanel(adjustment)
            }),
            ("Reset", { [weak self] in
                guard let self = self else { return }
                session.adjustmentReset()
                self.buildAdjustmentPanel(adjustment)
            }),
            ("Cancel", { [weak self] in
                guard let self = self else { return }
                session.adjustmentEnd(commit: false)
                self.activeAdjustment = nil
                self.openAdjustMenu()
            }),
        ])
    }

    private var balanceSliders: [PanelSlider] = []

    private func adjustmentTitle(_ adjustment: Adjustment) -> String {
        switch adjustment {
        case .hsb: return "Hue / Saturation / Brightness"
        case .colorBalance: return "Color Balance"
        case .curves: return "Curves"
        case .gradientMap: return "Gradient Map"
        case .gaussianBlur: return "Gaussian Blur"
        case .motionBlur: return "Motion Blur"
        case .perspectiveBlur: return "Perspective Blur"
        case .noise: return "Noise"
        case .sharpen: return "Sharpen"
        case .bloom: return "Bloom"
        case .glitch: return "Glitch"
        case .halftone: return "Halftone"
        case .chromaticAberration: return "Chromatic Aberration"
        case .liquify: return "Liquify"
        case .clone: return "Clone"
        case .plugin: return "Plugin Filter"
        @unknown default: return "Adjust"
        }
    }

    // MARK: - Selection

    @objc func openSelection() {
        finishCurrent(commit: true)
        guard let session = session else { return }
        mode = .selecting
        var selectKind: SelectKind = .rectangle
        var join: SelectionJoin = .add
        let p = panel
        openPanel(title: "Selection", kind: .selection)
        session.setTouchSelecting(how: SelectTouch(kind: selectKind, join: join, threshold: 0.18))

        p.addLabel("Drag on the canvas to select. Rectangles and ellipses are drawn by dragging.", size: 13)
        p.addSegment(["Rectangle", "Ellipse", "Freehand"], selected: 0) { index in
            selectKind = index == 0 ? .rectangle : (index == 1 ? .ellipse : .freehand)
            session.setTouchSelecting(how: SelectTouch(kind: selectKind, join: join, threshold: 0.18))
        }
        p.addSegment(["Add", "Subtract"], selected: 0) { index in
            join = index == 0 ? .add : .remove
            session.setTouchSelecting(how: SelectTouch(kind: selectKind, join: join, threshold: 0.18))
        }
        p.addButtons([
            ("Invert", { session.selectInvert(); self.refreshLayers() }),
            ("Deselect", { session.selectNone(); self.refreshLayers() }),
            ("Copy to Layer", { _ = session.copySelectionToLayer(); self.refreshLayers() }),
            ("Fill Selection", { session.fillSelection(); self.refreshLayers() }),
        ])
        p.addLabel("Feather", size: 12)
        p.addSlider("Feather Radius", value: 0, range: 0...0.5) { v in
            session.selectFeather(amount: v)
        }
        p.addButtons([
            ("Feather Done", { session.selectFeatherDone() }),
            ("Save Selection", {
                let index = session.saveSelection()
                self.savedSelectionShown = index
                self.alert("Selection Saved", "Saved as selection \(index + 1).")
            }),
            ("Load Saved", {
                if session.savedSelectionCount() == 0 {
                    self.alert("No saved selections", "Save a selection first.")
                } else {
                    _ = session.loadSelection(index: min(self.savedSelectionShown, session.savedSelectionCount() - 1))
                    self.refreshLayers()
                }
            }),
        ])
        p.addSpacer(4)
        p.addButton("Done Selecting", accent: true) { [weak self] in
            session.setTouchSelecting(how: nil)
            self?.mode = .idle
            self?.panel.isHidden = true
            self?.kind = .none
            self?.refreshLayers()
        }
        p.addButton("Close (keep selection)", accent: false) { [weak self] in
            self?.finishCurrent(commit: true)
        }
    }

    // MARK: - Transform

    @objc func openTransform() {
        finishCurrent(commit: true)
        guard let session = session else { return }
        guard var box = session.transformBegin() else {
            alert("Can't transform", blockedMessage(session.whyUnpainted()))
            return
        }
        mode = .transforming
        session.setTouchTransforming(transforming: TransformTouch(advancedMesh: false))

        var transformKind: TransformKind = .freeform
        var interpolation: Interpolation = .bicubic
        let p = panel
        openPanel(title: "Transform", kind: .transform)

        p.addLabel("Drag the box corners, edges and handles on the canvas. Apply keeps it; Cancel puts it back.", size: 13)
        p.addSegment(["Free", "Uniform", "Distort", "Warp"], selected: 0) { index in
            let kinds: [TransformKind] = [.freeform, .uniform, .distort, .warp]
            let picked = max(0, min(index, 3))
            transformKind = kinds[picked]
            box = session.transformSetKind(kind: transformKind) ?? box
            session.setTouchTransforming(transforming: TransformTouch(advancedMesh: picked == 3))
        }
        p.addButtons([
            ("Flip H", { box = session.transformApply(action: .flipHorizontal) ?? box }),
            ("Flip V", { box = session.transformApply(action: .flipVertical) ?? box }),
            ("Rotate 45°", { box = session.transformApply(action: .rotate45) ?? box }),
            ("Fit to Canvas", { box = session.transformApply(action: .fitToCanvas) ?? box }),
            ("Reset", { box = session.transformApply(action: .reset) ?? box }),
            ("Undo", { box = session.transformApply(action: .undo) ?? box }),
        ])
        var width = max(1, box.width)
        var height = max(1, box.height)
        p.addSlider("Width", value: min(width, max(width * 2, 2048)), range: 1...max(width * 2, 2048)) { v in
            width = v
            box = session.transformSetSize(width: width, height: height) ?? box
        }
        p.addSlider("Height", value: min(height, max(height * 2, 2048)), range: 1...max(height * 2, 2048)) { v in
            height = v
            box = session.transformSetSize(width: width, height: height) ?? box
        }
        p.addSlider("Angle", value: min(max(box.angle, -180), 180), range: -180...180) { v in
            box = session.transformSetAngle(degrees: v) ?? box
        }
        p.addSegment(["Nearest", "Bilinear", "Bicubic"], selected: 2) { index in
            let options: [Interpolation] = [.nearest, .bilinear, .bicubic]
            interpolation = options[max(0, min(index, 2))]
            session.transformSetInterpolation(interpolation: interpolation)
        }
        p.addButtons([
            ("Apply Transform", { [weak self] in
                session.transformEnd(commit: true)
                self?.mode = .idle
                self?.panel.isHidden = true
                self?.kind = .none
                self?.refreshLayers()
            }),
            ("Cancel Transform", { [weak self] in
                session.transformEnd(commit: false)
                self?.mode = .idle
                self?.panel.isHidden = true
                self?.kind = .none
                self?.refreshLayers()
            }),
        ])
    }

    // MARK: - Crop & Resize

    private func beginCrop() {
        guard let session = session else { return }
        if kind == .adjust { session.adjustmentEnd(commit: true); activeAdjustment = nil }
        session.transformEnd(commit: true)
        session.setTouchTransforming(transforming: nil)
        session.cropBegin()
        session.setTouchCropping(cropping: true)
        mode = .cropping
        let shown = session.cropShown()
        let p = panel
        openPanel(title: "Crop & Resize", kind: .crop)
        p.addLabel("Drag the crop frame and its handles on the canvas. Fingers move the canvas with it.", size: 13)
        if let shown = shown {
            p.addLabel("\(shown.sizeWidth) × \(shown.sizeHeight) px at \(Int(shown.dpi)) dpi", size: 14, colour: .white)
            var angle = shown.angle
            p.addSlider("Angle", value: min(max(angle, -45), 45), range: -45...45) { v in
                angle = v
                session.cropSetAngle(radians: v * Float.pi / 180)
                self.refreshCropReadout()
            }
            p.addButtons([
                ("Half Size", {
                    let current = session.cropShown()
                    let w = max(1, (current?.sizeWidth ?? 1) / 2)
                    let h = max(1, (current?.sizeHeight ?? 1) / 2)
                    session.cropSetSize(width: w, height: h)
                    self.refreshCropReadout()
                }),
                ("Double Size", {
                    let current = session.cropShown()
                    session.cropSetSize(width: (current?.sizeWidth ?? 1) * 2, height: (current?.sizeHeight ?? 1) * 2)
                    self.refreshCropReadout()
                }),
            ])
            p.addSwitch("Lock aspect ratio", on: shown.aspectLocked) { on in
                session.cropSetAspectLocked(on: on)
            }
            p.addSwitch("Resample", on: shown.resample) { on in
                session.cropSetResample(on: on)
            }
        }
        p.addButtons([
            ("Reset Crop", { session.cropReset(); self.buildCropRefresh() }),
            ("Apply Crop", { [weak self] in
                _ = session.cropEnd(keep: true)
                self?.mode = .idle
                self?.session?.setTouchCropping(cropping: false)
                self?.panel.isHidden = true
                self?.kind = .none
                self?.refreshLayers()
            }),
        ])
        p.addButton("Cancel Crop", accent: false) { [weak self] in
            _ = session.cropEnd(keep: false)
            self?.mode = .idle
            self?.session?.setTouchCropping(cropping: false)
            self?.panel.isHidden = true
            self?.kind = .none
            self?.refreshLayers()
        }
    }

    private func refreshCropReadout() {
        guard let session = session, let shown = session.cropShown(), kind == .crop else { return }
        _ = shown
        _ = panel
    }

    private func buildCropRefresh() {
        _ = session?.cropEnd(keep: false)
        beginCrop()
    }

    // MARK: - Text

    private func addText() {
        guard session != nil else { return }
        prompt(title: "Add Text", message: "The text is placed in the middle of the canvas.", text: "Text", action: "Add") { [weak self] text in
            guard let self = self, let session = self.session, !text.isEmpty else { return }
            let colour = session.color()
            let r = colour.count > 0 ? colour[0] : 0.1
            let g = colour.count > 1 ? colour[1] : 0.1
            let b = colour.count > 2 ? colour[2] : 0.1
            let scale = Float(UIScreen.main.scale)
            let width = Float(max(self.canvasView?.bounds.width ?? 1024, 1) * CGFloat(scale))
            let height = Float(max(self.canvasView?.bounds.height ?? 768, 1) * CGFloat(scale))
            let base = TextInfo(text: text, font: "sans-serif", style: "Medium", size: 0,
                                kerning: 0, tracking: 0, leading: 0, baseline: 0, opacity: 1,
                                align: .center, underline: false, outline: false, vertical: false,
                                allCaps: false, r: r, g: g, b: b, x: 0, y: 0, width: 0, runs: [])
            let placed = session.newTextPlaced(base: base, width: width, height: height, density: scale)
            if session.textBegin(id: nil, info: placed) != nil {
                session.textEnd(keep: true)
                self.refreshLayers()
            } else {
                self.alert("Can't add text", "There is no room for another layer.")
            }
        }
    }

    // MARK: - Brush studio

    @objc func openStudio() {
        finishCurrent(commit: true)
        guard let session = session else { return }
        let name = session.studioBegin()
        if name.isEmpty {
            alert("Brush Studio", "This brush can't be edited.")
            return
        }
        let p = panel
        openPanel(title: "Studio: \(name)", kind: .studio)

        var values = session.studioSettings(keys: studioKeys)
        while values.count < studioKeys.count { values.append(0) }
        p.addLabel("Sliders are 0–100% of each brush setting. Done keeps the edits for the current brush.", size: 12)
        let names: [String: String] = [
            "spacing": "Spacing", "spacing_jitter": "Spacing Jitter", "jitter_lateral": "Jitter Lateral",
            "jitter_linear": "Jitter Linear", "falloff": "Fall Off",
            "streamline": "StreamLine", "streamline_pressure": "StreamLine Pressure",
            "stabilization": "Stabilization", "motion_filtering": "Motion Filtering",
            "pen_taper_size": "Pencil Taper Size", "pen_taper_opacity": "Pencil Taper Opacity",
            "touch_taper_size": "Touch Taper Size", "touch_taper_opacity": "Touch Taper Opacity",
            "pressure_size": "Pressure Size", "pressure_flow": "Pressure Flow", "pressure_opacity": "Pressure Opacity",
            "tilt_opacity": "Tilt Opacity", "roll_size": "Roll Size", "max_size": "Max Size", "min_size": "Min Size",
            "max_opacity": "Max Opacity", "min_opacity": "Min Opacity", "flow": "Flow",
            "wet_edges": "Wet Edges", "burnt_edges": "Burnt Edges", "wet_dilution": "Wet Dilution",
            "wet_charge": "Wet Charge", "wet_pull": "Wet Pull", "stamp_hue": "Stamp Hue",
            "stamp_saturation": "Stamp Saturation", "stamp_lightness": "Stamp Brightness",
            "speed_size": "Speed Size", "speed_opacity": "Speed Opacity", "jitter_size": "Jitter Size",
            "jitter_opacity": "Jitter Opacity", "grain_scale": "Grain Scale", "grain_depth": "Grain Depth",
            "smudge_pull": "Smudge Pull", "orient_to_screen": "Orient to Screen",
        ]
        for (i, key) in studioKeys.enumerated() {
            let range: ClosedRange<Float> = (values[i] < 0) ? (-1...1) : (0...1)
            p.addSlider(names[key] ?? key, value: values[i], range: range) { v in
                values[i] = v
                session.setStudioSetting(key: key, value: v)
                self.onBrushesChanged?()
            }
        }
        p.addButtons([
            ("Done", {
                session.studioEnd(keep: true)
                self.kind = .none
                self.panel.isHidden = true
                self.onBrushesChanged?()
            }),
            ("Reset Brush", {
                session.studioReset()
                self.openStudio()
            }),
            ("Randomise", {
                _ = session.studioRandomise()
                self.openStudio()
            }),
            ("Discard", {
                session.studioEnd(keep: false)
                self.kind = .none
                self.panel.isHidden = true
                self.onBrushesChanged?()
            }),
        ])
    }

    /// The brush library's manage sheet: new, duplicate, rename, reset, delete.
    func openBrushManager(source: UIView) {
        guard let session = session else { return }
        let brush = session.currentBrush()
        let sheet = UIAlertController(title: brush.name, message: "Set \(brush.set + 1), brush \(brush.index + 1)",
                                      preferredStyle: .actionSheet)
        sheet.popoverPresentationController?.sourceView = source
        sheet.popoverPresentationController?.sourceRect = source.bounds
        sheet.addAction(UIAlertAction(title: "New Brush", style: .default) { [weak self] _ in
            if let index = session.newBrush(set: brush.set) {
                _ = session.selectBrush(set: brush.set, index: index)
                self?.onBrushesChanged?()
            }
        })
        sheet.addAction(UIAlertAction(title: "Duplicate Brush", style: .default) { [weak self] _ in
            if let index = session.duplicateBrush(set: brush.set, index: brush.index) {
                _ = session.selectBrush(set: brush.set, index: index)
                self?.onBrushesChanged?()
            }
        })
        sheet.addAction(UIAlertAction(title: "Rename…", style: .default) { [weak self] _ in
            self?.prompt(title: "Rename Brush", message: nil, text: brush.name, action: "Rename") { [weak self] name in
                if !name.isEmpty, session.renameBrush(set: brush.set, index: brush.index, name: name) {
                    self?.onBrushesChanged?()
                }
            }
        })
        sheet.addAction(UIAlertAction(title: "Reset to Original", style: .default) { [weak self] _ in
            if session.resetBrush(set: brush.set, index: brush.index) { self?.onBrushesChanged?() }
        })
        sheet.addAction(UIAlertAction(title: "Delete Brush", style: .destructive) { [weak self] _ in
            if session.deleteBrush(set: brush.set, index: brush.index) { self?.onBrushesChanged?() }
        })
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
        host?.present(sheet, animated: true, completion: nil)
    }

    // MARK: - Animation frames

    @objc func openAnimation() {
        finishCurrent(commit: true)
        guard let session = session else { return }
        let p = panel
        openPanel(title: "Animation", kind: .animation)
        refreshAnimationPanel()
        p.addSpacer(4)
        p.addButton("Close", accent: false) { [weak self] in
            self?.stopPlayback()
            self?.finishCurrent(commit: true)
        }
        _ = session
    }

    private func refreshAnimationPanel() {
        guard let session = session, kind == .animation else { return }
        let p = panel
        p.reset(title: "Animation")
        let count = session.animationFrameCount()
        let settings = session.animationSettings()
        p.addLabel("Frames: \(count) · \(settings?.fps ?? 12) fps", size: 15, colour: .white)
        p.addLabel("Each frame is a page of the artwork. Add Frame makes a new empty one above; draw in it, then play or export GIF / APNG.", size: 12)
        p.addButtons([
            ("Add Frame", { [weak self] in
                _ = session.addFrame()
                self?.refreshAnimationPanel()
            }),
            ("Duplicate Frame", { [weak self] in
                if let image = session.copyCanvas() {
                    _ = session.insertFrame(image: image, private: false)
                }
                self?.refreshAnimationPanel()
            }),
        ])
        p.addButtons([
            ("Play", { [weak self] in self?.startPlayback() }),
            ("Stop", { [weak self] in
                self?.stopPlayback()
                session.setPlayFrame(frame: nil)
            }),
        ])
        p.addButton("Export Animated GIF…", accent: false) { [weak self] in
            self?.onBrushesChanged?()
            self?.export(.gif)
        }
        p.addButton("Export Animated PNG…", accent: false) { [weak self] in
            self?.export(.apng)
        }
        p.addButton("Back to Actions", accent: false) { [weak self] in self?.openActions() }
    }

    private func startPlayback() {
        guard let session = session else { return }
        let count = session.animationFrameCount()
        guard count > 1 else {
            alert("Animation", "Add at least two frames to play them.")
            return
        }
        stopPlayback()
        isPlaying = true
        playIndex = 0
        let interval = max(Double(session.info().frameIntervalMs) / 1000.0, 0.05)
        playTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            guard let self = self, let session = self.session else { return }
            let total = max(session.animationFrameCount(), 1)
            session.setPlayFrame(frame: self.playIndex % total)
            self.playIndex = (self.playIndex + 1) % total
        }
    }

    private func stopPlayback() {
        isPlaying = false
        playTimer?.invalidate()
        playTimer = nil
        session?.setPlayFrame(frame: nil)
    }

    // MARK: - Layers

    /// The layers panel's "⋯" menu: all of the original app's layer operations that apply to the
    /// current layer.
    func openLayerMenu(source: UIView) {
        guard let session = session, let layer = currentLayer() else { return }
        let sheet = UIAlertController(title: layer.name, message: "Layer \(layer.id)", preferredStyle: .actionSheet)
        sheet.popoverPresentationController?.sourceView = source
        sheet.popoverPresentationController?.sourceRect = source.bounds

        func add(_ title: String, style: UIAlertAction.Style = .default, _ action: @escaping () -> Void) {
            sheet.addAction(UIAlertAction(title: title, style: style) { [weak self] _ in
                action()
                self?.refreshLayers()
            })
        }
        add("Rename…") { [weak self] in
            self?.prompt(title: "Rename Layer", message: nil, text: layer.name, action: "Rename") { [weak self] name in
                if !name.isEmpty { _ = session.renameLayer(id: layer.id, name: name) }
                self?.refreshLayers()
            }
        }
        add("Duplicate") { _ = session.duplicateLayer(id: layer.id) }
        add("Merge Down") { _ = session.mergeDown(id: layer.id) }
        add("Combine Down") { _ = session.combineDown(id: layer.id) }
        add("Add Mask") { _ = session.addMask(id: layer.id) }
        add("Merge Mask") { _ = session.mergeMask(id: layer.id) }
        add("Clear") { session.clearLayer() }
        add("Fill with Colour") { _ = session.fillLayer(id: layer.id) }
        add("Invert") { _ = session.invertLayer(id: layer.id) }
        add("Rasterise") { _ = session.rasterizeLayer(id: layer.id) }
        add(layer.alphaLock ? "Unlock Alpha" : "Alpha Lock") { _ = session.setLayerAlphaLock(id: layer.id, on: !layer.alphaLock) }
        add(layer.clipped ? "Remove Clipping Mask" : "Clipping Mask") { _ = session.setLayerClipped(id: layer.id, on: !layer.clipped) }
        add(layer.locked ? "Unlock Layer" : "Lock Layer") { _ = session.setLayerLocked(id: layer.id, on: !layer.locked) }
        add(layer.reference ? "Stop Reference" : "Use as Reference") { _ = session.setLayerReference(id: layer.id, on: !layer.reference) }
        add("Solo") { _ = session.setSolo(id: layer.id) }
        add("Delete", style: .destructive) { _ = session.deleteLayer(id: layer.id) }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
        host?.present(sheet, animated: true, completion: nil)
    }

    func openBlendMenu(source: UIView) {
        guard let session = session, let layer = currentLayer() else { return }
        let modes = blendModes()
        let sheet = UIAlertController(title: "Blend Mode", message: nil, preferredStyle: .actionSheet)
        sheet.popoverPresentationController?.sourceView = source
        sheet.popoverPresentationController?.sourceRect = source.bounds
        for mode in modes {
            let checked = mode.id == layer.blend ? " ✓" : ""
            sheet.addAction(UIAlertAction(title: mode.name + checked, style: .default) { [weak self] _ in
                _ = session.setLayerBlend(id: layer.id, blend: mode.id)
                self?.refreshLayers()
            })
        }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
        host?.present(sheet, animated: true, completion: nil)
    }

    func setLayerOpacity(_ opacity: Float) {
        guard let session = session, let layer = currentLayer() else { return }
        _ = session.setLayerOpacity(id: layer.id, opacity: opacity, done: true)
    }
}

/// The Curves graph: tap empty space to add a point, drag a point to move it, double-tap to remove.
final class CurveEditorView: UIControl {

    var points: [(CGFloat, CGFloat)] = [(0, 0), (1, 1)] {
        didSet { setNeedsDisplay() }
    }
    var onAdd: ((CGFloat, CGFloat) -> Void)?
    var onMove: ((Int, CGFloat, CGFloat) -> Void)?
    var onDelete: ((Int) -> Void)?

    private let inset: CGFloat = 18
    private var dragging: Int?
    private var lastTap = Date.distantPast
    private var lastIndex = -1

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = false
    }
    required init?(coder: NSCoder) { return nil }

    private var box: CGRect {
        return bounds.insetBy(dx: inset, dy: inset)
    }

    private func location(_ touch: UITouch) -> (CGFloat, CGFloat) {
        let p = touch.location(in: self)
        let b = box
        let x = min(max((p.x - b.minX) / max(b.width, 1), 0), 1)
        let y = min(max(1 - (p.y - b.minY) / max(b.height, 1), 0), 1)
        return (x, y)
    }

    private func nearest(_ touch: UITouch) -> (Int, CGFloat)? {
        let p = touch.location(in: self)
        let b = box
        var best = -1
        var bestDistance: CGFloat = 28
        for (i, pt) in points.enumerated() {
            let q = CGPoint(x: b.minX + pt.0 * b.width, y: b.minY + (1 - pt.1) * b.height)
            let d = hypot(q.x - p.x, q.y - p.y)
            if d < bestDistance {
                bestDistance = d
                best = i
            }
        }
        return best >= 0 ? (best, bestDistance) : nil
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        if let found = nearest(touch) {
            let now = Date()
            if found.0 == lastIndex, now.timeIntervalSince(lastTap) < 0.45, points.count > 2 {
                onDelete?(found.0)
                dragging = nil
                return true
            }
            lastTap = now
            lastIndex = found.0
            dragging = found.0
            return true
        }
        let (x, y) = location(touch)
        onAdd?(x, y)
        dragging = nil
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        guard let index = dragging else { return true }
        let (x, y) = location(touch)
        onMove?(index, x, y)
        return true
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        dragging = nil
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let b = box
        ctx.setFillColor(UIColor(white: 0.11, alpha: 1).cgColor)
        ctx.fill(b)
        // grid
        ctx.setStrokeColor(UIColor(white: 1, alpha: 0.1).cgColor)
        ctx.setLineWidth(1)
        for i in 0...4 {
            let t = CGFloat(i) / 4
            ctx.move(to: CGPoint(x: b.minX + t * b.width, y: b.minY))
            ctx.addLine(to: CGPoint(x: b.minX + t * b.width, y: b.maxY))
            ctx.move(to: CGPoint(x: b.minX, y: b.minY + t * b.height))
            ctx.addLine(to: CGPoint(x: b.maxX, y: b.minY + t * b.height))
        }
        ctx.strokePath()
        // baseline
        ctx.setStrokeColor(UIColor(white: 1, alpha: 0.24).cgColor)
        ctx.move(to: CGPoint(x: b.minX, y: b.maxY))
        ctx.addLine(to: CGPoint(x: b.maxX, y: b.minY))
        ctx.strokePath()
        guard !points.isEmpty else { return }
        let path = CGMutablePath()
        for (i, pt) in points.enumerated() {
            let q = CGPoint(x: b.minX + pt.0 * b.width, y: b.minY + (1 - pt.1) * b.height)
            if i == 0 { path.move(to: q) } else { path.addLine(to: q) }
        }
        ctx.setStrokeColor(UIColor(red: 0, green: 0x76 / 255, blue: 0xFD / 255, alpha: 1).cgColor)
        ctx.setLineWidth(2)
        ctx.addPath(path)
        ctx.strokePath()
        for (i, pt) in points.enumerated() {
            let q = CGPoint(x: b.minX + pt.0 * b.width, y: b.minY + (1 - pt.1) * b.height)
            let r: CGFloat = (i == dragging) ? 7 : 5
            ctx.setFillColor(UIColor.white.cgColor)
            ctx.fillEllipse(in: CGRect(x: q.x - r, y: q.y - r, width: r * 2, height: r * 2))
        }
    }
}
