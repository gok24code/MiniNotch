import AppKit
import Foundation
import ImageIO
import Observation

/// Temporary tray for files and captured screenshots dragged onto the notch shelf.
/// Persists existing file paths across launches with zero background work.
@MainActor
@Observable
final class FileShelfStore {
    struct ShelfItem: Identifiable, Equatable {
        let id: String
        let url: URL
        let icon: NSImage
        let isImage: Bool

        var name: String { url.lastPathComponent }

        static func == (lhs: ShelfItem, rhs: ShelfItem) -> Bool {
            lhs.id == rhs.id && lhs.url == rhs.url
        }
    }

    private static let storageKey = "fileShelfPaths"
    private static let autoClearKey = "fileShelfAutoClear"
    private static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "webp", "heic", "gif", "tiff", "bmp"]

    private(set) var items: [ShelfItem] = []

    var autoClearOnDragOut: Bool {
        didSet {
            defaults.set(autoClearOnDragOut, forKey: Self.autoClearKey)
        }
    }

    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        autoClearOnDragOut = defaults.bool(forKey: Self.autoClearKey)
        let saved = defaults.stringArray(forKey: Self.storageKey) ?? []
        items = saved.compactMap { path in
            guard FileManager.default.fileExists(atPath: path) else { return nil }
            let url = URL(fileURLWithPath: path)
            return Self.makeItem(for: url)
        }
        save()
    }

    @discardableResult
    func add(_ urls: [URL]) -> Int {
        let fileURLs = urls.filter(\.isFileURL)
        guard !fileURLs.isEmpty else { return 0 }

        var existingIDs = Set(items.map(\.id))
        var added = 0
        for url in fileURLs {
            let standardized = url.standardizedFileURL
            let id = standardized.path
            guard FileManager.default.fileExists(atPath: id), existingIDs.insert(id).inserted else {
                continue
            }
            items.append(Self.makeItem(for: standardized))
            added += 1
        }
        if added > 0 {
            save()
            onChange?()
        }
        return added
    }

    func remove(_ item: ShelfItem) {
        let before = items.count
        items.removeAll { $0.id == item.id }
        if items.count != before {
            ScreenCaptureService.deleteIfOwnedCapture(item.url)
            save()
            onChange?()
        }
    }

    func clear() {
        guard !items.isEmpty else { return }
        for item in items {
            ScreenCaptureService.deleteIfOwnedCapture(item.url)
        }
        items.removeAll()
        save()
        onChange?()
    }

    func pruneMissing() {
        let before = items.count
        items.removeAll { !FileManager.default.fileExists(atPath: $0.url.path) }
        if items.count != before {
            save()
            onChange?()
        }
    }

    func didFinishDragOut(_ item: ShelfItem, operation: NSDragOperation) {
        guard autoClearOnDragOut, !operation.isEmpty else { return }
        remove(item)
    }

    func preview(_ item: ShelfItem) {
        let index = items.firstIndex(where: { $0.id == item.id }) ?? 0
        QuickLookHelper.shared.preview(items.map(\.url), initialIndex: index)
    }

    func copyToPasteboard(_ item: ShelfItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([item.url as NSURL])
    }

    func shareViaAirDrop(_ item: ShelfItem) {
        AirDropService.share([item.url])
    }

    func shareAllViaAirDrop() {
        pruneMissing()
        AirDropService.share(items.map(\.url))
    }

    private func save() {
        defaults.set(items.map(\.id), forKey: Self.storageKey)
    }

    private static func makeItem(for url: URL) -> ShelfItem {
        let ext = url.pathExtension.lowercased()
        let isImage = imageExtensions.contains(ext)
        if isImage, let thumb = makeThumbnail(for: url, maxPixelSize: 48) {
            return ShelfItem(id: url.path, url: url, icon: thumb, isImage: true)
        }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 24, height: 24)
        return ShelfItem(id: url.path, url: url, icon: icon, isImage: isImage)
    }

    private static func makeThumbnail(for url: URL, maxPixelSize: CGFloat) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: 24, height: 24))
    }
}
