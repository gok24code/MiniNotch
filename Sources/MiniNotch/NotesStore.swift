import AppKit
import Foundation
import Observation

/// Lightweight persistent scratchpad stored in UserDefaults.
@MainActor
@Observable
final class NotesStore {
    private static let storageKey = "notchScratchpadText"

    var text: String {
        didSet {
            guard text != oldValue else { return }
            defaults.set(text, forKey: Self.storageKey)
            onChange?()
        }
    }

    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        text = defaults.string(forKey: Self.storageKey) ?? ""
    }

    var isEmpty: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func copyAll() {
        guard !text.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    func pasteFromClipboard(append: Bool = true) {
        guard let clip = NSPasteboard.general.string(forType: .string), !clip.isEmpty else { return }
        if append, !isEmpty {
            let separator = text.hasSuffix("\n") ? "" : "\n"
            text += separator + clip
        } else {
            text = clip
        }
    }

    func clear() {
        text = ""
    }
}
