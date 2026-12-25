import AppKit
@preconcurrency import Quartz

/// Quick Look preview coordinator for File Shelf items.
@MainActor
final class QuickLookHelper: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = QuickLookHelper()

    private var previewURLs: [URL] = []

    func preview(_ urls: [URL], initialIndex: Int = 0) {
        let valid = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !valid.isEmpty, let panel = QLPreviewPanel.shared() else { return }

        previewURLs = valid
        NSApp.activate()
        panel.dataSource = self
        panel.delegate = self
        panel.reloadData()
        if valid.indices.contains(initialIndex) {
            panel.currentPreviewItemIndex = initialIndex
        }
        panel.makeKeyAndOrderFront(nil)
    }

    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated { previewURLs.count }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        MainActor.assumeIsolated {
            guard previewURLs.indices.contains(index) else { return nil }
            return previewURLs[index] as NSURL
        }
    }
}
