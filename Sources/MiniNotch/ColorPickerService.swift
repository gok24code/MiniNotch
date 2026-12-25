import AppKit
import Observation
import SwiftUI

/// Samples any pixel on screen using the native macOS color sampler and copies its HEX value.
@MainActor
@Observable
final class ColorPickerService {
    private(set) var lastHex: String?
    private(set) var lastColor: Color?
    private(set) var isSampling = false

    @ObservationIgnored var onPicked: ((String, Color) -> Void)?

    func pickColor() {
        guard !isSampling else { return }
        isSampling = true

        let sampler = NSColorSampler()
        sampler.show { [weak self] selected in
            let rgb = selected?.usingColorSpace(.sRGB) ?? selected?.usingColorSpace(.deviceRGB)
            let components = rgb.map { (r: $0.redComponent, g: $0.greenComponent, b: $0.blueComponent) }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isSampling = false
                guard let c = components else { return }

                let ri = Int((min(max(c.r, 0), 1) * 255).rounded())
                let gi = Int((min(max(c.g, 0), 1) * 255).rounded())
                let bi = Int((min(max(c.b, 0), 1) * 255).rounded())
                let hex = String(format: "#%02X%02X%02X", ri, gi, bi)
                let color = Color(red: c.r, green: c.g, blue: c.b)

                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(hex, forType: .string)

                self.lastHex = hex
                self.lastColor = color
                self.onPicked?(hex, color)
            }
        }
    }

    func copyLastHex() {
        guard let lastHex else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(lastHex, forType: .string)
        if let lastColor {
            onPicked?(lastHex, lastColor)
        }
    }
}
