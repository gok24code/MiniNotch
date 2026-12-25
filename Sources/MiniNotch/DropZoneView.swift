import AppKit
import SwiftUI

/// Compact AirDrop mini-tab drop target. Highlights while a file drag is over it.
struct DropZoneView: View {
    let isTargeted: Bool

    /// The system AirDrop icon; SF Symbols has no public AirDrop glyph.
    private static let airDropIcon: NSImage? = {
        let path = "/System/Library/CoreServices/Finder.app/Contents/Applications/AirDrop.app"
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        return NSWorkspace.shared.icon(forFile: path)
    }()

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)

        Group {
            if let icon = Self.airDropIcon {
                Image(nsImage: icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 16, height: 16)
            } else {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 12, weight: .semibold))
            }
        }
        .scaleEffect(isTargeted ? 1.15 : 1)
        .accessibilityLabel("Drop files to AirDrop")
        .foregroundStyle(isTargeted ? Color.accentColor : .white.opacity(0.85))
        .frame(width: NotchGeometry.miniTabWidth, height: NotchGeometry.miniTabHeight)
        .background(shape.fill(isTargeted ? Color.accentColor.opacity(0.28) : .white.opacity(0.1)))
        .overlay(
            shape.strokeBorder(
                isTargeted ? Color.accentColor : .clear,
                lineWidth: 1.5
            )
        )
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isTargeted)
        .help("Drop files here to AirDrop")
    }
}
