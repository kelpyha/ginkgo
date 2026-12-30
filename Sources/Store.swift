import Foundation

/// Files live in <root>/<uuid>/<original name>. The folder's creation date is when the
/// file arrived; a ".released" marker means it was already dragged off the leaf.
final class Store {
    struct Item: Equatable {
        let folder: URL
        let file: URL
        let added: Date
    }

    static let releasedMarker = ".released"
    let root: URL
    private let fm = FileManager.default
    var onChange: (() -> Void)?

    static var defaultRoot: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Ginkgo/Held", isDirectory: true)
    }

    init(root: URL = Store.defaultRoot) {
        self.root = root
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
    }

    private func folders() -> [URL] {
        (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.creationDateKey],
                                     options: .skipsHiddenFiles)) ?? []
    }

    private func created(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? Date()
    }

    private func contents(_ folder: URL) -> [URL] {
        (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
    }

    /// Items currently on the leaf, oldest first.
    var items: [Item] {
        folders().compactMap { folder in
            guard !fm.fileExists(atPath: folder.appendingPathComponent(Store.releasedMarker).path),
                  let file = contents(folder).first else { return nil }
            return Item(folder: folder, file: file, added: created(folder))
        }.sorted { $0.added < $1.added }
    }

    func newFolder() throws -> URL {
        let url = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Moves the file in when allowed and on the same disk; otherwise copies, leaving the original.
    func add(_ source: URL, move: Bool) throws {
        let folder = try newFolder()
        let destination = folder.appendingPathComponent(source.lastPathComponent)
        do {
            if move && sameVolume(source, root) {
                do { try fm.moveItem(at: source, to: destination) }
                catch { try fm.copyItem(at: source, to: destination) }
            } else {
                try fm.copyItem(at: source, to: destination)
            }
        } catch {
            try? fm.removeItem(at: folder)
            throw error
        }
        onChange?()
    }

    func addData(_ data: Data, name: String) throws {
        let folder = try newFolder()
        try data.write(to: folder.appendingPathComponent(name))
        onChange?()
    }

    private func sameVolume(_ a: URL, _ b: URL) -> Bool {
        let key = URLResourceKey.volumeIdentifierKey
        guard let x = (try? a.resourceValues(forKeys: [key]))?.volumeIdentifier,
              let y = (try? b.resourceValues(forKeys: [key]))?.volumeIdentifier else { return false }
        return x.isEqual(y)
    }

    /// Off the leaf, but kept on disk until expiry so the receiving app can still read it.
    func release(_ item: Item) {
        fm.createFile(atPath: item.folder.appendingPathComponent(Store.releasedMarker).path, contents: nil)
        onChange?()
    }

    func discard(_ item: Item, toTrash: Bool) {
        remove(folder: item.folder, toTrash: toTrash)
        onChange?()
    }

    private func remove(folder: URL, toTrash: Bool) {
        if toTrash {
            // Trash the file itself so it keeps its real name there.
            for file in contents(folder) {
                if (try? fm.trashItem(at: file, resultingItemURL: nil)) == nil { return }
            }
        }
        try? fm.removeItem(at: folder)
    }

    func cleanUp(expireAfter: TimeInterval?, useTrash: Bool, now: Date = Date()) {
        var changed = false
        for folder in folders() {
            let age = now.timeIntervalSince(created(folder))
            if let limit = expireAfter, age >= limit {
                remove(folder: folder, toTrash: useTrash)
                changed = true
            } else if age > 600 && contents(folder).isEmpty {
                // Finder moved the file out. The age check protects downloads still in flight.
                try? fm.removeItem(at: folder)
            }
        }
        if changed { onChange?() }
    }
}
