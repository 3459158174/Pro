import UIKit
import QuartzCore
import Metal

/// The canvas: a `CAMetalLayer` the core draws into, and every touch on it handed to the core's
/// touches (`crates/core/src/touch.rs`), the same way the iPad app and the Android app do. The
/// core paints, moves and turns the canvas from the touches, and says what the app should do
/// (`TouchCommand`: undo, redo, fit, ...).
final class CanvasView: UIView {

    override class var layerClass: AnyClass { return CAMetalLayer.self }

    private var metalLayer: CAMetalLayer { return layer as! CAMetalLayer }

    /// The id `acquireLayer` gave the layer; `attachWindow` takes it from here.
    private(set) var layerID: UInt64 = 0

    /// The session this view draws; set by the controller when it makes the artwork.
    var session: CanvasSession?

    /// What the touches asked of the interface (undo, redo, fit, ...).
    var onCommands: (([TouchCommand]) -> Void)?

    /// Each touch's id for the core while it is down, by the touch.
    private var ids: [ObjectIdentifier: UInt64] = [:]
    private var nextId: UInt64 = 1
    /// The touches' next wait (a hold, an airbrush's next dab) running out.
    private var tick: Timer?

    private var attachedSize: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        isOpaque = true
        backgroundColor = .black
        metalLayer.device = MTLCreateSystemDefaultDevice()
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.framebufferOnly = false
        metalLayer.contentsScale = UIScreen.main.scale
    }

    required init?(coder: NSCoder) { return nil }

    deinit {
        tick?.invalidate()
    }

    /// Pixels to one of this view's points.
    private var screenScale: CGFloat {
        return window?.screen.scale ?? UIScreen.main.scale
    }

    /// Hands the layer over to the core and starts its render thread.
    func attach(session: CanvasSession) {
        let scale = screenScale
        metalLayer.contentsScale = scale
        contentScaleFactor = scale
        let pixels = CGSize(width: max(1, (bounds.width * scale).rounded()),
                            height: max(1, (bounds.height * scale).rounded()))
        if layerID == 0 {
            layerID = acquireLayer(layer: UInt64(UInt(bitPattern: Unmanaged.passRetained(metalLayer).toOpaque())))
            guard layerID != 0 else { return }
        }
        attachedSize = pixels
        do {
            try session.attachWindow(window: layerID,
                                      width: UInt32(pixels.width),
                                      height: UInt32(pixels.height))
        } catch {
            print("attachWindow failed: \(error)")
        }
    }

    func detach(session: CanvasSession) {
        tick?.invalidate()
        tick = nil
        ids.removeAll()
        session.detachWindow()
        attachedSize = .zero
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = screenScale
        metalLayer.contentsScale = scale
        contentScaleFactor = scale
        let pixels = CGSize(width: max(1, (bounds.width * scale).rounded()),
                            height: max(1, (bounds.height * scale).rounded()))
        guard attachedSize != .zero else { return }
        if pixels != attachedSize {
            attachedSize = pixels
            session?.resizeWindow(width: UInt32(pixels.width), height: UInt32(pixels.height))
        }
    }

    // MARK: - Touches

    /// One sample of a touch as the core takes it: pixels (the screen's, not points), the
    /// pressure 0..1 the force is of the most the screen senses, the pen's tilt and lean, the
    /// event's clock in milliseconds, and the barrel roll (0 on iOS 12, which has none).
    private func sample(_ touch: UITouch) -> PenSample {
        let at = touch.preciseLocation(in: self)
        let scale = screenScale
        let pencil = touch.type == .pencil
        let pressure = penPressure(force: Double(touch.force), most: Double(touch.maximumPossibleForce))
        let tilt = pencil ? Double.pi / 2 - Double(touch.altitudeAngle) : 0
        var lean = pencil ? Double(touch.azimuthAngle(in: self)) + Double.pi / 2 : 0
        lean = lean.truncatingRemainder(dividingBy: 2 * Double.pi)
        if lean < 0 { lean += 2 * Double.pi }
        return PenSample(x: Float(at.x * scale),
                         y: Float(at.y * scale),
                         pressure: pressure,
                         tilt: Float(tilt),
                         orientation: Float(lean),
                         timeMs: touch.timestamp * 1000,
                         roll: 0)
    }

    private func kind(of touch: UITouch) -> PointerKind {
        return touch.type == .pencil ? .stylus : .finger
    }

    /// The touch's samples in this event: those the system coalesced since the last, then the
    /// latest.
    private func samples(of touch: UITouch, in event: UIEvent?) -> [PenSample] {
        let all = event?.coalescedTouches(for: touch) ?? []
        let list = all.isEmpty ? [touch] : all
        return list.map { sample($0) }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let session = session else { return }
        var out: [TouchCommand] = []
        for touch in touches {
            let key = ObjectIdentifier(touch)
            let id = nextId
            nextId &+= 1
            ids[key] = id
            if touch.type == .pencil {
                // its pressure reaches as far as its most force
                session.setPenPressureScale(scale: penPressureScale(most: Double(touch.maximumPossibleForce)))
            }
            out += session.touchDown(id: id, kind: kind(of: touch), samples: samples(of: touch, in: event))
        }
        obey(out)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let session = session else { return }
        var moves: [TouchMove] = []
        for touch in touches {
            guard let id = ids[ObjectIdentifier(touch)] else { continue }
            moves.append(TouchMove(id: id, samples: samples(of: touch, in: event)))
        }
        guard !moves.isEmpty else { return }
        obey(session.touchMoves(moves: moves))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let session = session else { return }
        var out: [TouchCommand] = []
        for touch in touches {
            guard let id = ids.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
            out += session.touchUp(id: id, samples: samples(of: touch, in: event))
        }
        obey(out)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let session = session else { return }
        var out: [TouchCommand] = []
        for touch in touches {
            guard let id = ids.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
            out += session.touchCancelOne(id: id)
        }
        obey(out)
    }

    /// Hands what the touches asked to the app, and waits for the touches' next deadline.
    private func obey(_ out: [TouchCommand]) {
        if !out.isEmpty {
            onCommands?(out)
        }
        tick?.invalidate()
        tick = nil
        guard let session = session, let due = session.touchDeadline() else { return }
        let wait = max(0.001, due / 1000 - CACurrentMediaTime())
        tick = Timer.scheduledTimer(withTimeInterval: wait, repeats: false) { [weak self] _ in
            guard let self = self, let session = self.session else { return }
            self.obey(session.touchTick(nowMs: CACurrentMediaTime() * 1000))
        }
    }
}
