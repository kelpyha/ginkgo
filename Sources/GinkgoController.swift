import AppKit

final class GinkgoPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class GinkgoController {
    enum State { case hidden, ready, open, tucked }

    private let store: Store
    private let panel: GinkgoPanel
    let leaf: GinkgoView
    private let hotKey = HotKey()
    private(set) var state = State.hidden

    // How much of the 400pt sprite sits off the top-left of the screen, as (left, top).
    // Bigger numbers put the leaf closer to the corner.
    private let out = NSPoint(x: 140, y: 110)
    private let tuck = NSPoint(x: 310, y: 245)
    // Degrees the leaf is swung up toward the top edge in each position.
    private let hiddenSwing: CGFloat = 40
    private let tuckedSwing: CGFloat = 16
    private var swing: CGFloat = 40
    // Size in each position, so the leaf grows as it comes out.
    private let hiddenScale: CGFloat = 0.45
    private let tuckedScale: CGFloat = 0.8
    private var scale: CGFloat = 0.45
    private let duration = 0.6
    private let easing = CAMediaTimingFunction(controlPoints: 0.45, 0.05, 0.25, 1)

    /// The part of the window the open leaf occupies. The rest is only room for the swing.
    private var openRect: NSRect {
        let f = panel.frame
        let size = NSSize(width: canvasSize - out.x, height: canvasSize - out.y)
        return NSRect(x: f.minX, y: f.maxY - size.height, width: size.width, height: size.height)
    }
    private var deadline: Date?          // when a tucked leaf gives up and leaves
    private var hoverSince: Date?
    private var awaySince: Date?
    private var graceUntil = Date.distantPast
    private var idleDragCount = NSPasteboard(name: .drag).changeCount
    private var timer: Timer?

    init(store: Store) {
        self.store = store
        leaf = GinkgoView(store: store)
        panel = GinkgoPanel(contentRect: NSRect(x: 0, y: 0, width: canvasSize, height: canvasSize),
                          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        // Above apps, menu bar and Dock, but just under the image being dragged.
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.draggingWindow)) - 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let container = NSView(frame: NSRect(x: 0, y: 0, width: canvasSize, height: canvasSize))
        container.wantsLayer = true
        container.addSubview(leaf)
        panel.contentView = container

        leaf.onDrop = { [weak self] in
            guard let self else { return }
            self.restartCountdown()
            self.graceUntil = Date().addingTimeInterval(0.8)  // let the user see it land
            self.set(.open)
        }
        leaf.onCleared = { [weak self] in self?.set(.hidden) }
        hotKey.onPress = { [weak self] in self?.grab() }

        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in self?.tick() }
        timer.tolerance = 0.02
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func grab() {
        if state == .hidden { place() }
        set(.ready)
    }

    /// From the Settings window.
    func show() {
        if state == .hidden { place() }
        restartCountdown()
        graceUntil = Date().addingTimeInterval(4)
        set(.open)
    }

    func storeChanged() {
        leaf.reload()
        if store.items.isEmpty && !leaf.draggingOut && (state == .tucked || state == .open)
            && Date() > graceUntil { set(.hidden) }
    }

    private func restartCountdown() { deadline = Date().addingTimeInterval(Prefs.hideAfter) }

    private func place() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.screens[0]
        let area = screen.visibleFrame  // just below the menu bar, so the Apple menu stays clickable
        panel.setFrame(NSRect(x: area.minX, y: area.maxY - canvasSize, width: canvasSize, height: canvasSize), display: false)
        leaf.setFrameOrigin(origin(offBy: NSPoint(x: canvasSize, y: canvasSize)))
        leaf.reload()
        // Draw the off-screen start before animating. Otherwise the first animation after
        // launch begins from wherever the view was created, in plain sight.
        panel.orderFrontRegardless()
        panel.displayIfNeeded()
        CATransaction.flush()
    }

    /// Where the sprite goes inside the window for a given amount off screen.
    private func origin(offBy offset: NSPoint) -> NSPoint {
        NSPoint(x: -offset.x, y: offset.y)
    }

    /// Swings (counterclockwise, upward) and scales the leaf about the screen corner.
    private func pose(_ degrees: CGFloat, _ scale: CGFloat, in layer: CALayer) -> CATransform3D {
        // sublayerTransform is applied around the layer's anchor point.
        let x = -layer.anchorPoint.x * layer.bounds.width
        let y = canvasSize - layer.anchorPoint.y * layer.bounds.height
        var t = CATransform3DMakeTranslation(x, y, 0)
        t = CATransform3DRotate(t, degrees * .pi / 180, 0, 0, 1)
        t = CATransform3DScale(t, scale, scale, 1)
        return CATransform3DTranslate(t, -x, -y, 0)
    }

    private func animateLeaf(swing degrees: CGFloat, scale: CGFloat, duration: TimeInterval) {
        guard let layer = panel.contentView?.layer else { return }
        // Start from wherever an interrupted animation has got to.
        var from = (swing: swing, scale: self.scale)
        if layer.animation(forKey: "pose") != nil, let now = layer.presentation()?.sublayerTransform {
            from = (atan2(now.m12, now.m11) * 180 / .pi, hypot(now.m11, now.m12))
        }
        swing = degrees
        self.scale = scale
        layer.sublayerTransform = pose(degrees, scale, in: layer)
        // Keyframes keep the corner fixed; interpolating the two end matrices would let it drift.
        let animation = CAKeyframeAnimation(keyPath: "sublayerTransform")
        animation.values = (0...30).map { step -> CATransform3D in
            let t = CGFloat(step) / 30
            return pose(from.swing + (degrees - from.swing) * t, from.scale + (scale - from.scale) * t, in: layer)
        }
        animation.duration = duration
        animation.timingFunction = easing
        layer.add(animation, forKey: "pose")
    }

    private func set(_ new: State) {
        guard new != state else { return }
        state = new
        hoverSince = nil
        awaySince = nil
        leaf.tucked = new == .tucked
        // While tucked, clicks pass straight through; hovering is detected by the timer.
        panel.ignoresMouseEvents = new == .tucked || new == .hidden
        if new != .hidden { panel.orderFrontRegardless() }

        let offset = new == .hidden ? NSPoint(x: canvasSize, y: canvasSize) : (new == .tucked ? tuck : out)
        let time = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : duration
        animateLeaf(swing: new == .hidden ? hiddenSwing : (new == .tucked ? tuckedSwing : 0),
                    scale: new == .hidden ? hiddenScale : (new == .tucked ? tuckedScale : 1), duration: time)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = time
            context.timingFunction = easing
            leaf.animator().setFrameOrigin(origin(offBy: offset))
        }, completionHandler: { [weak self] in
            if let self, self.state == .hidden { self.panel.orderOut(nil) }
        })
    }

    private func tick() {
        let now = Date()
        let mouseDown = NSEvent.pressedMouseButtons & 1 != 0
        let board = NSPasteboard(name: .drag)
        if !mouseDown { idleDragCount = board.changeCount }

        // Command-G is only ours while a file (or image) is in the air.
        var draggingFile = false
        if mouseDown && board.changeCount != idleDragCount && !leaf.draggingOut {
            let wanted = ["public.file-url", "public.png", "public.tiff", "com.apple.pasteboard.promised-file-url",
                          "com.apple.pasteboard.promised-file-content-type", "Apple files promise pasteboard type"]
            draggingFile = (board.types ?? []).contains { wanted.contains($0.rawValue) }
        }
        hotKey.isEnabled = draggingFile

        let mouse = NSEvent.mouseLocation
        let frame = panel.frame
        // Only the open leaf catches clicks, not the spare room around it.
        if (state == .open || state == .ready) && !leaf.draggingOut {
            panel.ignoresMouseEvents = !openRect.contains(mouse)
        }
        // Decided afresh on every tick, so the highlight can't get stuck on.
        let onLeaf = NSPoint(x: mouse.x - frame.minX + out.x, y: frame.maxY - mouse.y + out.y)
        leaf.highlighted = draggingFile && (state == .open || state == .ready)
            && openRect.contains(mouse) && GinkgoView.leafContains(onLeaf)

        switch state {
        case .hidden:
            break
        case .ready:
            if !mouseDown {
                if store.items.isEmpty && now > graceUntil { set(.hidden) }
                else { restartCountdownIfNeeded(); set(.open) }
            }
        case .open:
            if openRect.insetBy(dx: -10, dy: -10).contains(mouse) || leaf.confirming {
                awaySince = nil
            } else if now > graceUntil {
                if awaySince == nil { awaySince = now }
                if now.timeIntervalSince(awaySince!) > 0.35 { set(store.items.isEmpty ? .hidden : .tucked) }
            }
        case .tucked:
            // Mouse position in the leaf's own (top-left origin) coordinates.
            // Undo the swing and shrink first: (x, y) are measured right and down from the corner.
            let x = mouse.x - frame.minX, y = frame.maxY - mouse.y, a = tuckedSwing * .pi / 180
            let point = NSPoint(x: (x * cos(a) - y * sin(a)) / tuckedScale + tuck.x,
                                y: (x * sin(a) + y * cos(a)) / tuckedScale + tuck.y)
            if frame.contains(mouse) && GinkgoView.leafContains(point) {
                if hoverSince == nil { hoverSince = now }
                if now.timeIntervalSince(hoverSince!) > 0.12 { set(.open) }
            } else {
                hoverSince = nil
                if let deadline, now > deadline { set(.hidden) }
            }
        }
    }

    private func restartCountdownIfNeeded() {
        if deadline == nil || deadline! < Date() { restartCountdown() }
    }
}
