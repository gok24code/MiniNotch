import AppKit

/// Where the panel sits on a screen, and the frames it uses in its collapsed
/// and expanded states. Notched displays get a panel flush with the hardware
/// notch; other displays get a floating island inside the menu bar.
struct NotchGeometry: Equatable {
    enum Style: Equatable {
        case notch, island
    }

    /// Side wing widths for temporary toasts, active timer, meeting countdown, Awake, and capture dots.
    static let chargeToastWingWidth: CGFloat = 52
    static let colorToastWingWidth: CGFloat = 78
    static let trackToastWingWidth: CGFloat = 96
    static let timerWingWidth: CGFloat = 68
    static let calendarWingWidth: CGFloat = 58
    static let awakeWingWidth: CGFloat = 66
    static let captureWingWidth: CGFloat = 22
    /// Gap between the island and the top screen edge (and the menu bar bottom).
    static let islandGap: CGFloat = 4
    /// Compact header strip dimensions.
    static let tileSpacing: CGFloat = 4
    static let miniTabWidth: CGFloat = 30
    static let miniTabHeight: CGFloat = 28
    static let shelfMiniTabWidth: CGFloat = 34
    static let batteryPillWidth: CGFloat = 58
    static let minimumExpandedWidth: CGFloat = 380
    /// Height of the compact mini-tab strip below the notch when expanded.
    static let expandedContentHeight: CGFloat = 44
    /// Height of the camera preview area in mirror mode.
    static let mirrorContentHeight: CGFloat = 200
    /// Shared drawer bottom inset.
    static let drawerBottomPadding: CGFloat = 10
    /// Always Awake list metrics.
    static let awakeHeaderHeight: CGFloat = 24
    static let awakeRowHeight: CGFloat = 28
    static let awakeRowSpacing: CGFloat = 4
    static let awakeListBottomPadding: CGFloat = 10
    static let awakeMaxVisibleRows = 3
    /// File shelf list metrics.
    static let shelfRowHeight: CGFloat = 30
    static let shelfRowSpacing: CGFloat = 4
    static let shelfFooterHeight: CGFloat = 24
    static let shelfMaxVisibleRows = 3
    /// Clipboard history list metrics.
    static let clipboardRowHeight: CGFloat = 34
    static let clipboardRowSpacing: CGFloat = 4
    static let clipboardFooterHeight: CGFloat = 24
    static let clipboardMaxVisibleRows = 4
    /// Calendar drawer metrics.
    static let calendarRowHeight: CGFloat = 34
    static let calendarRowSpacing: CGFloat = 4
    static let calendarMaxVisibleRows = 3
    /// Dropdown tools menu drawer metrics.
    static let menuRowHeight: CGFloat = 27
    static let menuRowSpacing: CGFloat = 3
    /// Fixed drawer heights.
    static let mediaDrawerHeight: CGFloat = 74
    static let timerDrawerHeight: CGFloat = 66
    static let notesDrawerHeight: CGFloat = 112
    static let systemDrawerHeight: CGFloat = 86
    /// Max height for the Bluetooth + Audio devices drawer before scrolling.
    static let devicesMaxHeight: CGFloat = 196
    /// Concave ear radius of the expanded notch; the ears extend past the body on both sides.
    static let notchEarRadius: CGFloat = 10

    let screenFrame: NSRect
    let style: Style
    /// Size of the shape when collapsed: the hardware notch, or the island pill.
    let collapsedSize: CGSize
    /// Distance from the top screen edge to the top of the shape.
    let topInset: CGFloat
    /// Compact strip width computed for the active mini-tabs.
    let expandedWidth: CGFloat

    init(screen: NSScreen, islandWidth: CGFloat, expandedWidth: CGFloat) {
        screenFrame = screen.frame
        self.expandedWidth = expandedWidth

        let notchHeight = screen.safeAreaInsets.top
        if notchHeight > 0,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            style = .notch
            collapsedSize = CGSize(width: screen.frame.width - left.width - right.width, height: notchHeight)
            topInset = 0
        } else {
            let measured = screen.frame.maxY - screen.visibleFrame.maxY
            let menuBarHeight = measured > 0 ? measured : NSStatusBar.system.thickness
            let height = max(menuBarHeight - 2 * Self.islandGap, 20)
            style = .island
            collapsedSize = CGSize(width: islandWidth, height: height)
            topInset = ((menuBarHeight - height) / 2).rounded()
        }
    }

    /// Space above the expanded content: clears the camera housing on a notch.
    var contentTopPadding: CGFloat {
        switch style {
        case .notch: collapsedSize.height
        case .island: 8
        }
    }

    /// Ear radius while expanded. Islands float, so they have no ears.
    var expandedEarRadius: CGFloat {
        style == .notch ? Self.notchEarRadius : 0
    }

    var expandedSize: CGSize {
        CGSize(
            width: max(expandedWidth, collapsedSize.width + 120),
            height: contentTopPadding + Self.expandedContentHeight
        )
    }

    var mirrorSize: CGSize {
        CGSize(width: expandedSize.width, height: contentTopPadding + Self.mirrorContentHeight)
    }

    @MainActor
    static func expandedWidth(for settings: AppSettings) -> CGFloat {
        var widths: [CGFloat] = [batteryPillWidth]
        if settings.isModuleEnabled(.airDrop) { widths.append(miniTabWidth) }
        if settings.isModuleEnabled(.shelf) { widths.append(shelfMiniTabWidth) }
        if settings.isModuleEnabled(.clipboard) { widths.append(miniTabWidth) }
        if settings.isModuleEnabled(.media) { widths.append(miniTabWidth) }
        if settings.isModuleEnabled(.timer) { widths.append(miniTabWidth) }
        if settings.isModuleEnabled(.calendar) { widths.append(miniTabWidth) }
        if settings.isModuleEnabled(.awake) { widths.append(miniTabWidth) }
        // Always keep the dropdown Tools menu tab visible.
        widths.append(miniTabWidth)

        let gaps = CGFloat(max(widths.count - 1, 0)) * tileSpacing
        let total = 24 + widths.reduce(0, +) + gaps + 16
        return max(total, minimumExpandedWidth)
    }

    static func menuHeight(rowCount: Int) -> CGFloat {
        let rows = CGFloat(max(rowCount, 1))
        return rows * menuRowHeight + max(rows - 1, 0) * menuRowSpacing + drawerBottomPadding
    }

    static func awakeListHeight(taskCount: Int) -> CGFloat {
        let rows = CGFloat(min(max(taskCount, 1), awakeMaxVisibleRows))
        let rowsHeight = rows * awakeRowHeight + (rows - 1) * awakeRowSpacing
        return awakeHeaderHeight + 6 + rowsHeight + awakeListBottomPadding
    }

    static func shelfHeight(itemCount: Int) -> CGFloat {
        guard itemCount > 0 else { return 64 }
        let rows = CGFloat(min(itemCount, shelfMaxVisibleRows))
        return rows * shelfRowHeight
            + max(rows - 1, 0) * shelfRowSpacing
            + 6
            + shelfFooterHeight
            + drawerBottomPadding
    }

    static func clipboardHeight(itemCount: Int, isEnabled: Bool) -> CGFloat {
        guard isEnabled, itemCount > 0 else { return 64 }
        let rows = CGFloat(min(itemCount, clipboardMaxVisibleRows))
        return rows * clipboardRowHeight
            + max(rows - 1, 0) * clipboardRowSpacing
            + 6
            + clipboardFooterHeight
            + drawerBottomPadding
    }

    static func calendarHeight(eventCount: Int, accessState: CalendarMonitor.AccessState) -> CGFloat {
        guard accessState == .authorized, eventCount > 0 else { return 64 }
        let rows = CGFloat(min(eventCount, calendarMaxVisibleRows))
        return rows * calendarRowHeight
            + max(rows - 1, 0) * calendarRowSpacing
            + drawerBottomPadding
    }

    static func devicesHeight(
        accessories: [BluetoothBatteryMonitor.Accessory],
        outputCount: Int,
        hasVolumeSlider: Bool
    ) -> CGFloat {
        let btRowsHeight: CGFloat
        if accessories.isEmpty {
            btRowsHeight = 22
        } else {
            let rowHeights = accessories.reduce(CGFloat(0)) { $0 + ($1.detail == nil ? 26 : 32) }
            btRowsHeight = rowHeights + CGFloat(max(accessories.count - 1, 0)) * 4
        }
        let btSection: CGFloat = 15 + 4 + btRowsHeight

        let volumeRowHeight: CGFloat = hasVolumeSlider ? 32 : 0
        let outRowsHeight: CGFloat = outputCount == 0
            ? 22
            : CGFloat(outputCount) * 26 + CGFloat(max(outputCount - 1, 0)) * 4
        let outSection: CGFloat = 15 + 4 + volumeRowHeight + outRowsHeight

        let total = btSection + 10 + outSection + drawerBottomPadding
        return min(total, devicesMaxHeight)
    }

    func expandedFrame(extraHeight: CGFloat = 0) -> NSRect {
        frame(for: CGSize(
            width: expandedSize.width + 2 * expandedEarRadius,
            height: expandedSize.height + extraHeight
        ))
    }

    var mirrorFrame: NSRect {
        frame(for: CGSize(width: mirrorSize.width + 2 * expandedEarRadius, height: mirrorSize.height))
    }

    /// The collapsed shape plus `wingWidth` on each side.
    func collapsedFrame(wingWidth: CGFloat = 0) -> NSRect {
        frame(for: CGSize(width: collapsedSize.width + 2 * wingWidth, height: collapsedSize.height))
    }

    /// A frame of `size`, horizontally centered, `topInset` below the top screen edge.
    private func frame(for size: CGSize) -> NSRect {
        NSRect(
            x: (screenFrame.midX - size.width / 2).rounded(),
            y: screenFrame.maxY - topInset - size.height,
            width: size.width,
            height: size.height
        )
    }
}
