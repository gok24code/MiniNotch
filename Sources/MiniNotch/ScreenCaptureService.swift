import Foundation

/// Interactive screen capture that drops the resulting PNG straight onto the File Shelf.
@MainActor
final class ScreenCaptureService {
    private var isCapturing = false

    func captureToShelf(completion: @escaping @MainActor @Sendable (URL) -> Void) {
        guard !isCapturing else { return }
        isCapturing = true

        let dir = Self.capturesDirectory()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let filename = "Capture_\(formatter.string(from: Date())).png"
        let targetURL = dir.appendingPathComponent(filename)

        Task { [weak self] in
            let succeeded = await Self.runInteractiveCapture(to: targetURL)
            guard let self else { return }
            self.isCapturing = false
            if succeeded {
                completion(targetURL)
            }
        }
    }

    nonisolated private static func runInteractiveCapture(to targetURL: URL) async -> Bool {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                process.arguments = ["-i", "-x", targetURL.path]
                do {
                    try process.run()
                    process.waitUntilExit()
                    let ok = process.terminationStatus == 0 && FileManager.default.fileExists(atPath: targetURL.path)
                    continuation.resume(returning: ok)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
    }

    static func capturesDirectory() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return appSupport
            .appendingPathComponent("MiniNotch", isDirectory: true)
            .appendingPathComponent("Captures", isDirectory: true)
    }

    static func deleteIfOwnedCapture(_ url: URL) {
        let capturesPath = capturesDirectory().standardizedFileURL.path
        let targetPath = url.standardizedFileURL.path
        guard targetPath.hasPrefix(capturesPath + "/") else { return }
        try? FileManager.default.removeItem(atPath: targetPath)
    }
}
