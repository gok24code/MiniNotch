import Observation
import SwiftUI

/// UI state shared between the window controller and the SwiftUI views.
@MainActor
@Observable
final class NotchViewModel {
    enum ActiveDrawer: Equatable {
        case shelf, clipboard, media, timer, calendar, awake, menu, notes, devices, system
    }

    var isExpanded = false
    var isDropTargeted = false
    var isAirDropTargeted = false
    var isShelfTargeted = false
    /// Width added on each side of the collapsed shape for toasts, active timer, meeting, Awake, or capture dots.
    var wingWidth: CGFloat = 0
    var isShowingChargeToast = false
    var colorToastHex: String?
    var colorToastColor: Color?
    var trackToastTitle: String?
    var trackToastIsSpotify = false
    /// Created on first use so AVFoundation stays idle until the mirror is opened.
    var mirror: CameraMirror?
    var isMirroring = false
    /// Currently open drawer below the compact mini-tab strip.
    var activeDrawer: ActiveDrawer?
    var drawerHeight: CGFloat = 0

    var style: NotchGeometry.Style = .notch
    var collapsedSize: CGSize = .zero
    var expandedSize: CGSize = .zero
    var mirrorSize: CGSize = .zero
    var contentTopPadding: CGFloat = 0
    var expandedEarRadius: CGFloat = 0

    func apply(_ geometry: NotchGeometry) {
        style = geometry.style
        collapsedSize = geometry.collapsedSize
        expandedSize = geometry.expandedSize
        mirrorSize = geometry.mirrorSize
        contentTopPadding = geometry.contentTopPadding
        expandedEarRadius = geometry.expandedEarRadius
    }
}
