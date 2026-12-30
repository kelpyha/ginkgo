import AppKit
import QuickLookThumbnailing

let canvasSize: CGFloat = 400

/// A ginkgo leaf: stem in the top-left corner, fan opening down and to the right.
final class GinkgoView: NSView {
    private let store: Store
    private let scroll = NSScrollView(frame: NSRect(x: 170, y: 142, width: 160, height: 160))
    private let grid = FlippedView()
    private let hint = NSTextField(labelWithString: "Drop files here")
    private let allHandle = DragHandle(frame: NSRect(x: 202, y: 304, width: 92, height: 22))
    private let clearButton = PillButton(frame: NSRect(x: 322, y: 119, width: 54, height: 21))
    private let badge = BadgeView(frame: NSRect(x: 320, y: 255, width: 24, height: 24))
    private let artView = NSImageView(frame: NSRect(x: 0, y: 0, width: canvasSize, height: canvasSize))
    private let promiseQueue = OperationQueue()
    private var shown: [Store.Item] = []
    var onDrop: () -> Void = {}
    var onCleared: () -> Void = {}
    var highlighted = false { didSet { if highlighted != oldValue { showArt() } } }
    var tucked = false { didSet { showContents() } }
    var draggingOut = false
    private(set) var confirming = false
    /// Asks before clearing. Replaceable so it can be tested without a dialog.
    var confirmClear: (Int) -> Bool = GinkgoView.askToClear

    override var isFlipped: Bool { true }

    init(store: Store) {
        self.store = store
        super.init(frame: NSRect(x: 0, y: 0, width: canvasSize, height: canvasSize))
        wantsLayer = true
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.documentView = grid
        hint.font = .systemFont(ofSize: 15, weight: .semibold)
        hint.textColor = GinkgoView.ink
        hint.alignment = .center
        hint.frame = NSRect(x: 160, y: 210, width: 180, height: 22)
        artView.unregisterDraggedTypes()
        artView.wantsLayer = true
        showArt()
        clearButton.title = "Clear"
        clearButton.toolTip = "Clear all files from the leaf"
        clearButton.onClick = { [weak self] in self?.clearFiles() }
        [artView, scroll, hint, allHandle, clearButton, badge].forEach(addSubview)

        var types: [NSPasteboard.PasteboardType] = [.fileURL, .png, .tiff]
        types += NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }
        registerForDraggedTypes(types)
        reload()
    }
    required init?(coder: NSCoder) { fatalError() }

    func reload() {
        if draggingOut { return }  // don't destroy the view that owns a live drag
        shown = store.items
        grid.subviews.forEach { $0.removeFromSuperview() }
        for (i, item) in shown.enumerated() {
            let tile = TileView(frame: NSRect(x: 6 + CGFloat(i % 2) * 76, y: 6 + CGFloat(i / 2) * 76, width: 72, height: 72))
            tile.configure(item: item, owner: self)
            grid.addSubview(tile)
        }
        let rows = (shown.count + 1) / 2
        grid.frame = NSRect(x: 0, y: 0, width: 160, height: max(160, CGFloat(rows) * 76 + 8))
        // A single file sits in the middle of the blade.
        if shown.count == 1 { grid.subviews.first?.setFrameOrigin(NSPoint(x: 44, y: 44)) }
        allHandle.owner = self
        allHandle.items = shown
        badge.count = shown.count
        showContents()
    }

    /// Tucked, only the leaf and the count show; open, the files do.
    private func showContents() {
        scroll.isHidden = tucked
        hint.isHidden = tucked || !shown.isEmpty
        allHandle.isHidden = tucked || shown.count < 2
        clearButton.isHidden = tucked || shown.isEmpty
        badge.isHidden = !tucked || shown.isEmpty
    }

    // MARK: drawing

    static let ink = NSColor(srgbRed: 0.33, green: 0.2, blue: 0.02, alpha: 1)

    /// Leaf.svg, turned so the stem sits in the top-left corner and the fan opens down and right.
    /// Rendered once at 2x; the same pixels answer "is the mouse on the leaf?".
    private static let art: NSBitmapImageRep = {
        let pixels = Int(canvasSize) * 2
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = NSSize(width: canvasSize, height: canvasSize)
        guard let url = Bundle.main.url(forResource: "Leaf", withExtension: "svg"),
              let svg = NSImage(contentsOf: url) else {
            NSLog("Ginkgo: Leaf.svg is missing from the app")
            return rep
        }
        let context = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        // Work in top-left coordinates, like the view.
        let cg = context.cgContext
        cg.translateBy(x: 0, y: canvasSize)
        cg.scaleBy(x: 1, y: -1)
        cg.translateBy(x: 4, y: 8)          // where the end of the stem lands
        cg.rotate(by: 96 * .pi / 180)
        cg.scaleBy(x: 2.45, y: 2.45)
        cg.translateBy(x: -49.9, y: -197.6) // end of the stem in the SVG's 216pt box
        NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
        svg.draw(in: NSRect(x: 0, y: 0, width: 216, height: 216), from: .zero,
                 operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }()

    /// `point` is in the view's top-left coordinates.
    static func leafContains(_ point: NSPoint) -> Bool {
        let x = Int(point.x * 2), y = Int(point.y * 2)
        guard x >= 0, y >= 0, x < art.pixelsWide, y < art.pixelsHigh else { return false }
        return (art.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.3
    }

    private static let normalImage: NSImage = {
        let image = NSImage(size: NSSize(width: canvasSize, height: canvasSize))
        image.addRepresentation(art)
        return image
    }()

    /// A richer, brighter copy for when a file is over the leaf.
    private static let litImage: NSImage = {
        guard let input = CIImage(bitmapImageRep: art), let filter = CIFilter(name: "CIColorControls") else { return normalImage }
        filter.setValue(input, forKey: kCIInputImageKey)
        filter.setValue(1.35, forKey: kCIInputSaturationKey)
        filter.setValue(0.04, forKey: kCIInputBrightnessKey)
        guard let output = filter.outputImage,
              let cg = CIContext().createCGImage(output, from: input.extent) else { return normalImage }
        return NSImage(cgImage: cg, size: normalImage.size)
    }()

    /// Fixed images that are only ever swapped, so colour can't build up over repaints.
    private func showArt() {
        artView.image = highlighted ? GinkgoView.litImage : GinkgoView.normalImage
        let shadow = NSShadow()
        shadow.shadowColor = highlighted ? .white : NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = highlighted ? 14 : 8
        shadow.shadowOffset = highlighted ? .zero : NSSize(width: 2, height: -4)
        artView.shadow = shadow
    }

    // MARK: dropping onto the leaf

    private func accepts(_ sender: NSDraggingInfo) -> NSDragOperation {
        if sender.draggingSource is TileView || sender.draggingSource is DragHandle { return [] }
        let mask = sender.draggingSourceOperationMask
        for op: NSDragOperation in [.copy, .generic, .move] where mask.contains(op) { return op }
        return []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        accepts(sender)
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { accepts(sender) }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let board = sender.draggingPasteboard
        let mask = sender.draggingSourceOperationMask
        // Only take the original away if the app it came from permits a move.
        let move = mask.contains(.move) || mask.contains(.generic)

        let urls = (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? [])
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        if !urls.isEmpty {
            var ok = false
            for url in urls {
                do { try store.add(url, move: move); ok = true }
                catch { report(error) }
            }
            if ok { onDrop() }
            return ok
        }

        // Photos, Mail, browsers etc. hand over a "promise" and write the file afterwards.
        if let receivers = board.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver],
           !receivers.isEmpty {
            for receiver in receivers {
                guard let folder = try? store.newFolder() else { continue }
                receiver.receivePromisedFiles(atDestination: folder, options: [:], operationQueue: promiseQueue) { _, error in
                    DispatchQueue.main.async {
                        if let error { self.report(error); return }
                        self.reload()
                        self.onDrop()  // the file may land after the leaf has left
                    }
                }
            }
            onDrop()
            return true
        }

        if let image = NSImage(pasteboard: board), let tiff = image.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            let stamp = DateFormatter()
            stamp.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
            do { try store.addData(png, name: "Image \(stamp.string(from: Date())).png") }
            catch { report(error); return false }
            onDrop()
            return true
        }
        return false
    }

    func report(_ error: Error) {
        NSLog("Ginkgo: %@", error.localizedDescription)
        NSSound.beep()
    }

    // MARK: clearing

    func clearFiles() {
        let items = store.items
        guard !items.isEmpty, !confirming else { return }
        confirming = true  // keeps the leaf open while the question is up
        defer { confirming = false }
        guard confirmClear(items.count) else { return }
        items.forEach { store.discard($0, toTrash: Prefs.useTrash) }
        reload()
        if store.items.isEmpty { onCleared() }
    }

    private static func askToClear(_ count: Int) -> Bool {
        let files = count == 1 ? "1 file" : "\(count) files"
        let alert = NSAlert()
        alert.messageText = "Clear \(files) from Ginkgo?"
        alert.informativeText = Prefs.useTrash
            ? "They will be moved to the Trash."
            : "They will be permanently deleted. This can't be undone."
        let clear = alert.addButton(withTitle: "Clear")
        clear.keyEquivalent = ""  // a stray Return must not clear anything
        clear.hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        NSApp.activate(ignoringOtherApps: true)
        alert.window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.draggingWindow)))
        return alert.runModal() == .alertFirstButtonReturn
    }

    // MARK: actions from tiles

    func dragFinished(_ items: [Store.Item], operation: NSDragOperation) {
        draggingOut = false
        if operation.contains(.delete) {
            items.forEach { store.discard($0, toTrash: true) }
        } else if operation != [] {
            items.forEach { store.release($0) }
        }
        reload()
    }

    func trash(_ item: Store.Item) { store.discard(item, toTrash: true) }
}

final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

final class BadgeView: NSView {
    var count = 0 { didSet { needsDisplay = true } }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        NSBezierPath(ovalIn: bounds).fill()
        let text = "\(count)" as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .bold),
            .foregroundColor: GinkgoView.ink]
        let size = text.size(withAttributes: attrs)
        text.draw(at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2), withAttributes: attrs)
    }
}

final class PillButton: NSView {
    var title = ""
    var onClick: () -> Void = {}

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        // Sliding off before letting go cancels.
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick() }
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.45).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill()
        let text = title as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: NSColor.white]
        let size = text.size(withAttributes: attrs)
        text.draw(at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2), withAttributes: attrs)
    }
}

/// Shared drag-out behaviour.
class DragSourceView: NSView, NSDraggingSource {
    weak var owner: GinkgoView?
    private var down: NSPoint?
    var dragItems: [Store.Item] { [] }
    private var inFlight: [Store.Item] = []

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func mouseDown(with event: NSEvent) { down = event.locationInWindow }

    override func mouseDragged(with event: NSEvent) {
        guard let start = down,
              hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 3 else { return }
        down = nil
        inFlight = dragItems
        let here = convert(event.locationInWindow, from: nil)
        let dragging = inFlight.enumerated().map { i, item -> NSDraggingItem in
            let d = NSDraggingItem(pasteboardWriter: item.file as NSURL)
            let offset = CGFloat(min(i, 4)) * 4
            d.setDraggingFrame(NSRect(x: here.x - 24 + offset, y: here.y - 24 + offset, width: 48, height: 48),
                               contents: NSWorkspace.shared.icon(forFile: item.file.path))
            return d
        }
        guard !dragging.isEmpty else { return }
        owner?.draggingOut = true
        beginDraggingSession(with: dragging, event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .move, .generic, .link, .delete] : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        owner?.dragFinished(inFlight, operation: operation)
    }
}

final class DragHandle: DragSourceView {
    var items: [Store.Item] = [] { didSet { needsDisplay = true } }
    override var dragItems: [Store.Item] { items }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.35).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 11, yRadius: 11).fill()
        let text = "Drag all \(items.count)" as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: NSColor.white]
        let size = text.size(withAttributes: attrs)
        text.draw(at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2), withAttributes: attrs)
    }
}

final class TileView: DragSourceView {
    private var item: Store.Item!
    private let image = NSImageView(frame: NSRect(x: 10, y: 18, width: 52, height: 48))
    private let label = NSTextField(labelWithString: "")
    override var dragItems: [Store.Item] { [item] }

    func configure(item: Store.Item, owner: GinkgoView) {
        self.item = item
        self.owner = owner
        label.stringValue = item.file.lastPathComponent
        label.font = .systemFont(ofSize: 9, weight: .medium)
        label.textColor = .black
        label.alignment = .center
        label.lineBreakMode = .byTruncatingMiddle
        label.frame = NSRect(x: 3, y: 3, width: 66, height: 13)
        image.imageScaling = .scaleProportionallyUpOrDown
        image.image = NSWorkspace.shared.icon(forFile: item.file.path)
        image.unregisterDraggedTypes()
        addSubview(image)
        wantsLayer = true
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
        shadow.shadowBlurRadius = 4
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        self.shadow = shadow
        addSubview(label)
        toolTip = item.file.lastPathComponent

        let request = QLThumbnailGenerator.Request(fileAt: item.file, size: CGSize(width: 52, height: 48),
                                                   scale: 2, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak image] thumb, _ in
            guard let thumb else { return }
            DispatchQueue.main.async { image?.image = thumb.nsImage }
        }

        let menu = NSMenu()
        for (title, action) in [("Open", #selector(open)), ("Show in Finder", #selector(reveal)),
                                ("Move to Trash", #selector(trashIt))] {
            menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
        }
        self.menu = menu
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.withAlphaComponent(0.9).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 9, yRadius: 9).fill()
    }

    override func mouseUp(with event: NSEvent) { if event.clickCount == 2 { open() } }
    @objc private func open() { NSWorkspace.shared.open(item.file) }
    @objc private func reveal() { NSWorkspace.shared.activateFileViewerSelecting([item.file]) }
    @objc private func trashIt() { owner?.trash(item) }
}
