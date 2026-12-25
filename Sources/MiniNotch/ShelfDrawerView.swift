import AppKit
import SwiftUI

/// Expandable file shelf drawer: holds dragged files and captured screenshots
/// for quick drag-out, Quick Look preview, clipboard copy, or AirDrop sharing.
struct ShelfDrawerView: View {
    let shelf: FileShelfStore
    let isTargeted: Bool
    let onDropTargetChange: (Bool) -> Void
    let onDrop: ([URL]) -> Void
    let onCaptureScreen: () -> Void

    var body: some View {
        Group {
            if shelf.items.isEmpty {
                emptyState
            } else {
                populatedState
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, 12)
        .padding(.bottom, NotchGeometry.drawerBottomPadding)
        .foregroundStyle(.white)
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            onDrop(files)
            return !files.isEmpty
        } isTargeted: { targeted in
            onDropTargetChange(targeted)
        }
    }

    private var emptyState: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return HStack(spacing: 8) {
            Image(systemName: "tray.and.arrow.down.fill")
                .font(.system(size: 13))
                .foregroundStyle(isTargeted ? Color.accentColor : .white.opacity(0.65))
            Text("Drop files or capture")
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.65))
                .lineLimit(1)
            Spacer()
            Button {
                onCaptureScreen()
            } label: {
                Label("Capture", systemImage: "camera.viewfinder")
            }
            .buttonStyle(CompactPillButtonStyle(tint: .white.opacity(0.16)))
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(shape.fill(Color.accentColor.opacity(isTargeted ? 0.2 : 0.05)))
        .overlay(
            shape.strokeBorder(
                isTargeted ? Color.accentColor : .white.opacity(0.18),
                style: StrokeStyle(lineWidth: 1, dash: [5, 4])
            )
        )
    }

    private var populatedState: some View {
        VStack(spacing: 6) {
            ScrollView {
                VStack(spacing: NotchGeometry.shelfRowSpacing) {
                    ForEach(shelf.items) { item in
                        ShelfRow(item: item, shelf: shelf)
                    }
                }
            }
            .scrollIndicators(.hidden)

            HStack(spacing: 5) {
                Text("\(shelf.items.count) \(shelf.items.count == 1 ? "file" : "files")")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.55))

                Spacer()

                Button {
                    onCaptureScreen()
                } label: {
                    Image(systemName: "camera.viewfinder")
                        .font(.system(size: 10.5))
                }
                .buttonStyle(CompactPillButtonStyle(tint: .white.opacity(0.14)))
                .help("Capture area to Shelf (⌃⌥S)")

                Button {
                    shelf.autoClearOnDragOut.toggle()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: shelf.autoClearOnDragOut ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 9))
                        Text("Pop")
                    }
                }
                .buttonStyle(CompactPillButtonStyle(
                    tint: shelf.autoClearOnDragOut ? .orange.opacity(0.32) : .white.opacity(0.12)
                ))
                .help("Auto-remove item after dragging it to another app")

                Button("AirDrop") {
                    shelf.shareAllViaAirDrop()
                }
                .buttonStyle(CompactPillButtonStyle(tint: .accentColor.opacity(0.28)))

                Button("Clear") {
                    shelf.clear()
                }
                .buttonStyle(CompactPillButtonStyle(tint: .white.opacity(0.12)))
            }
            .frame(height: NotchGeometry.shelfFooterHeight)
        }
    }
}

private struct ShelfRow: View {
    let item: FileShelfStore.ShelfItem
    let shelf: FileShelfStore

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 7) {
                Image(nsImage: item.icon)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 20, height: 20)
                    .clipShape(RoundedRectangle(cornerRadius: item.isImage ? 4 : 2, style: .continuous))

                Text(item.name)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
            }
            .contentShape(Rectangle())
            .overlay {
                ShelfDragHandle(url: item.url, previewImage: item.icon) { operation in
                    shelf.didFinishDragOut(item, operation: operation)
                }
            }

            Button {
                shelf.preview(item)
            } label: {
                Image(systemName: "eye")
                    .font(.system(size: 10.5))
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.75))
            .help("Quick Look")

            Button {
                shelf.copyToPasteboard(item)
            } label: {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 10.5))
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.75))
            .help("Copy file")

            Button {
                shelf.shareViaAirDrop(item)
            } label: {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 10.5))
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.75))
            .help("AirDrop")

            Button {
                shelf.remove(item)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .frame(width: 18, height: 18)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.5))
            .help("Remove")
        }
        .padding(.horizontal, 8)
        .frame(height: NotchGeometry.shelfRowHeight)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.white.opacity(0.08))
        )
    }
}

private struct ShelfDragHandle: NSViewRepresentable {
    let url: URL
    let previewImage: NSImage
    let onDragEnded: (NSDragOperation) -> Void

    func makeNSView(context: Context) -> DraggableFileNSView {
        let view = DraggableFileNSView()
        view.url = url
        view.previewImage = previewImage
        view.onDragEnded = onDragEnded
        return view
    }

    func updateNSView(_ nsView: DraggableFileNSView, context: Context) {
        nsView.url = url
        nsView.previewImage = previewImage
        nsView.onDragEnded = onDragEnded
    }
}

private final class DraggableFileNSView: NSView, NSDraggingSource {
    var url: URL?
    var previewImage: NSImage?
    var onDragEnded: ((NSDragOperation) -> Void)?

    private var mouseDownEvent: NSEvent?

    override func mouseDown(with event: NSEvent) {
        mouseDownEvent = event
    }

    override func mouseDragged(with event: NSEvent) {
        guard let url, let start = mouseDownEvent else { return }
        let dx = event.locationInWindow.x - start.locationInWindow.x
        let dy = event.locationInWindow.y - start.locationInWindow.y
        guard hypot(dx, dy) >= 3 else { return }
        mouseDownEvent = nil

        let draggingItem = NSDraggingItem(pasteboardWriter: url as NSURL)
        let thumb = previewImage ?? NSWorkspace.shared.icon(forFile: url.path)
        let frame = NSRect(x: 0, y: 0, width: 28, height: 28)
        draggingItem.setDraggingFrame(frame, contents: thumb)
        beginDraggingSession(with: [draggingItem], event: start, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .move, .link] : .copy
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onDragEnded?(operation)
    }
}

private struct CompactPillButtonStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(tint.opacity(configuration.isPressed ? 0.65 : 1)))
    }
}
