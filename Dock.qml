import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: dockWindow

    // Screen assigned by shell.qml Variants
    property var targetScreen: null
    screen: targetScreen

    color: "transparent"
    visible: !ConfigService.forceHidden

    // Wayland Layer Shell configuration
    WlrLayershell.namespace: "qs-dock"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Fullscreen & layer priority
    readonly property bool fullscreenActive: targetScreen
        ? AppService.hasFullscreenOnMonitor(targetScreen.name)
        : false

    WlrLayershell.layer: {
        if (ConfigService.fullscreenBehavior === "overlay")
            return WlrLayer.Overlay;
        if (ConfigService.fullscreenBehavior === "below")
            return WlrLayer.Top;
        // "hide" mode: stay on Overlay normally (never toggle on auto-hide so
        // Hyprland never replays layersIn slide), drop to Top only in fullscreen
        return fullscreenActive ? WlrLayer.Top : WlrLayer.Overlay;
    }

    // Optional screen space reservation (never active during autoHide/hideWhenOccupied/smartHide)
    readonly property bool reserveNow: ConfigService.reserveSpace
        && !ConfigService.autoHide
        && !ConfigService.hideWhenOccupied
        && !ConfigService.smartHide
    exclusionMode: reserveNow ? ExclusionMode.Normal : ExclusionMode.Ignore
    exclusiveZone: reserveNow ? (restPillHeight + ConfigService.bottomMargin) : 0

    // Anchor bottom-center ONLY with generous headroom for Apple parting-wave expansion + tooltip
    anchors {
        bottom: true
    }

    readonly property int maxMagnifiedIcon: Math.ceil(ConfigService.iconSize * Math.max(1.0, ConfigService.magnificationScale))
    readonly property int maxWaveExtraWidth: Math.ceil(
        ConfigService.iconSize * Math.max(0, ConfigService.magnificationScale - 1.0)
        * Math.max(2.0, ConfigService.magnificationRadius * 1.15)
    )

    implicitWidth: Math.min(
        targetScreen ? targetScreen.width : 1920,
        Math.max(restPillWidth + maxWaveExtraWidth + 96, 480)
    )
    implicitHeight: maxMagnifiedIcon + ConfigService.bottomMargin + 128

    // -------------------------------------------------------------------------
    // Incremental ListModel Sync (Zero Delegate Churn -> Buttery Animations!)
    // -------------------------------------------------------------------------
    ListModel {
        id: dockModel
    }

    property int modelVersion: 0

    function syncDockModel() {
        const src = AppService.dockItems || [];
        const srcKeys = {};
        for (let i = 0; i < src.length; i++) {
            srcKeys[src[i].key] = true;
        }

        // 1. Remove items no longer present
        for (let i = dockModel.count - 1; i >= 0; i--) {
            if (!srcKeys[dockModel.get(i).key]) {
                dockModel.remove(i);
            }
        }

        // 2. Insert, move, and update in-place to match exact order
        for (let i = 0; i < src.length; i++) {
            const it = src[i];
            let existingIdx = -1;
            for (let j = i; j < dockModel.count; j++) {
                if (dockModel.get(j).key === it.key) {
                    existingIdx = j;
                    break;
                }
            }

            const rowObj = {
                key: String(it.key),
                itemType: String(it.type),
                appId: String(it.appId || ""),
                pinnedIndex: Number(it.pinnedIndex),
                isPinned: Boolean(it.pinned),
                appName: String(it.name || ""),
                iconName: String(it.icon || ""),
                windowCount: Number(it.windowCount || 0),
                isRunning: Boolean(it.isRunning),
                isActive: Boolean(it.isActive),
                isUrgent: Boolean(it.isUrgent)
            };

            if (existingIdx === -1) {
                dockModel.insert(i, rowObj);
            } else {
                if (existingIdx !== i) {
                    dockModel.move(existingIdx, i, 1);
                }
                const cur = dockModel.get(i);
                if (cur.itemType !== rowObj.itemType) dockModel.setProperty(i, "itemType", rowObj.itemType);
                if (cur.appId !== rowObj.appId) dockModel.setProperty(i, "appId", rowObj.appId);
                if (cur.pinnedIndex !== rowObj.pinnedIndex) dockModel.setProperty(i, "pinnedIndex", rowObj.pinnedIndex);
                if (cur.isPinned !== rowObj.isPinned) dockModel.setProperty(i, "isPinned", rowObj.isPinned);
                if (cur.appName !== rowObj.appName) dockModel.setProperty(i, "appName", rowObj.appName);
                if (cur.iconName !== rowObj.iconName) dockModel.setProperty(i, "iconName", rowObj.iconName);
                if (cur.windowCount !== rowObj.windowCount) dockModel.setProperty(i, "windowCount", rowObj.windowCount);
                if (cur.isRunning !== rowObj.isRunning) dockModel.setProperty(i, "isRunning", rowObj.isRunning);
                if (cur.isActive !== rowObj.isActive) dockModel.setProperty(i, "isActive", rowObj.isActive);
                if (cur.isUrgent !== rowObj.isUrgent) dockModel.setProperty(i, "isUrgent", rowObj.isUrgent);
            }
        }

        dockWindow.modelVersion += 1;
        Qt.callLater(dockWindow.updateWaveFrame);
    }

    Connections {
        target: AppService
        function onDockItemsChanged() {
            dockWindow.syncDockModel();
        }
    }

    Component.onCompleted: syncDockModel()

    // -------------------------------------------------------------------------
    // Auto-Hide, Empty-Workspace Reveal, Smart-Hide & Fullscreen State Machine
    // -------------------------------------------------------------------------
    property bool dockHovered: false
    property bool edgeHovered: false
    property bool revealRequested: false

    readonly property int slotPitch: ConfigService.iconSize + ConfigService.iconSpacing
    readonly property int sepWidth: 16
    readonly property int restPillHeight: ConfigService.iconSize + 24

    readonly property real restContentWidth: {
        const _v = dockWindow.modelVersion;
        let w = 0;
        for (let i = 0; i < dockModel.count; i++) {
            const row = dockModel.get(i);
            w += (row && row.itemType === "separator") ? sepWidth : slotPitch;
        }
        return Math.max(48, w);
    }

    readonly property int restPillWidth: Math.max(96, Math.ceil(restContentWidth) + 24)

    readonly property bool workspaceHasWindows: targetScreen
        ? AppService.hasWindowsOnActiveWorkspace(targetScreen.name)
        : false

    readonly property bool windowOverlapsDock: (ConfigService.smartHide && targetScreen)
        ? AppService.hasWindowOverlap(targetScreen.name, restPillWidth, restPillHeight, ConfigService.bottomMargin)
        : false

    readonly property bool shouldAutoHideNow: {
        if (fullscreenActive && ConfigService.fullscreenBehavior === "hide")
            return true;
        if (ConfigService.autoHide)
            return true;
        if (ConfigService.hideWhenOccupied && workspaceHasWindows)
            return true;
        if (ConfigService.smartHide && windowOverlapsDock)
            return true;
        return false;
    }

    readonly property bool keepVisible: windowPointer.hovered
        || dockHovered || edgeHovered || revealRequested || contextMenu.isOpen || downloadsPopup.isOpen || isDragging

    property bool dockHidden: false

    function evaluateVisibility() {
        if (fullscreenActive && ConfigService.fullscreenBehavior === "hide") {
            if (keepVisible && ConfigService.revealOnEdge) {
                hideTimer.stop();
                if (dockHidden && !showTimer.running) {
                    if (ConfigService.showDelayMs <= 0) dockHidden = false;
                    else showTimer.start();
                }
            } else {
                showTimer.stop();
                hideTimer.stop();
                dockHidden = true;
            }
            return;
        }

        if (!shouldAutoHideNow) {
            showTimer.stop();
            hideTimer.stop();
            dockHidden = false;
            return;
        }

        if (keepVisible) {
            hideTimer.stop();
            if (dockHidden) {
                if (ConfigService.showDelayMs <= 0) dockHidden = false;
                else if (!showTimer.running) showTimer.start();
            }
        } else {
            showTimer.stop();
            if (!dockHidden) {
                if (ConfigService.hideDelayMs <= 0) dockHidden = true;
                else if (!hideTimer.running) hideTimer.start();
            }
        }
    }

    Timer {
        id: showTimer
        interval: Math.max(0, ConfigService.showDelayMs)
        repeat: false
        onTriggered: {
            if (dockWindow.keepVisible)
                dockWindow.dockHidden = false;
        }
    }

    Timer {
        id: hideTimer
        interval: Math.max(0, ConfigService.hideDelayMs)
        repeat: false
        onTriggered: {
            if (dockWindow.shouldAutoHideNow && !dockWindow.keepVisible)
                dockWindow.dockHidden = true;
        }
    }

    onShouldAutoHideNowChanged: evaluateVisibility()
    onKeepVisibleChanged: evaluateVisibility()
    onFullscreenActiveChanged: evaluateVisibility()

    // -------------------------------------------------------------------------
    // Zero-Allocation 240fps Apple macOS Parting-Wave Physics Engine
    //   - ZERO JS array/object allocations per frame
    //   - ZERO Wayland mask / input-region commits during hover
    //   - Direct imperative update of icon x / width / scale + pill width
    // -------------------------------------------------------------------------
    property bool pointerActive: false
    property bool pointerLocked: false
    property real targetRestX: restContentWidth / 2
    property string hoveredKey: ""
    property string hoveredName: ""
    property int hoveredIndex: -1
    property real hoveredCenterInStage: 0
    property real hoveredIconScale: 1.0
    property real currentTotalWidth: restContentWidth

    readonly property bool waveEngaged: pointerActive
        && ConfigService.enableMagnification
        && ConfigService.magnificationScale > 1.001
        && !isDragging
        && !contextMenu.isOpen
        && !downloadsPopup.isOpen
        && !dockHidden

    property real waveStrength: waveEngaged ? 1.0 : 0.0
    Behavior on waveStrength {
        NumberAnimation {
            duration: ConfigService.duration(150)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0.22, 1.0, 0.36, 1.0, 1.0, 1.0]
        }
    }

    property real smoothRestX: targetRestX
    Behavior on smoothRestX {
        enabled: dockWindow.waveStrength > 0.04
        NumberAnimation {
            duration: ConfigService.duration(65)
            easing.type: Easing.OutQuad
        }
    }

    onWaveStrengthChanged: updateWaveFrame()
    onSmoothRestXChanged: updateWaveFrame()
    onRestContentWidthChanged: updateWaveFrame()

    Connections {
        target: ConfigService
        function onIconSizeChanged() { dockWindow.updateWaveFrame(); }
        function onIconSpacingChanged() { dockWindow.updateWaveFrame(); }
        function onMagnificationScaleChanged() { dockWindow.updateWaveFrame(); }
        function onMagnificationRadiusChanged() { dockWindow.updateWaveFrame(); }
        function onEnableMagnificationChanged() { dockWindow.updateWaveFrame(); }
    }

    function updateWaveFrame() {
        const n = dockModel.count;
        const base = ConfigService.iconSize;
        const gap = ConfigService.iconSpacing;
        const pitch = base + gap;
        const maxS = ConfigService.magnificationScale;
        const radiusPx = Math.max(pitch * 1.1, ConfigService.magnificationRadius * pitch);
        const strength = dockWindow.waveStrength;
        const cursorRestX = dockWindow.smoothRestX;
        const sepW = dockWindow.sepWidth;

        let restCursor = 0;
        let curX = 0;

        for (let i = 0; i < n; i++) {
            const row = dockModel.get(i);
            const del = iconRepeater.itemAt(i);
            const isSep = row && row.itemType === "separator";

            if (isSep) {
                if (del) {
                    del.x = curX;
                    del.width = sepW;
                    del.iconScale = 1.0;
                }
                restCursor += sepW;
                curX += sepW;
            } else {
                const restCenter = restCursor + pitch * 0.5;
                let s = 1.0;
                if (strength > 0.001) {
                    const d = Math.abs(cursorRestX - restCenter);
                    if (d < radiusPx) {
                        const bell = 0.5 * (1.0 + Math.cos(Math.PI * d / radiusPx));
                        s = 1.0 + (maxS - 1.0) * strength * bell;
                    }
                }
                const w = base * s + gap;
                if (del) {
                    del.x = curX;
                    del.width = w;
                    del.iconScale = s;
                }
                if (i === dockWindow.hoveredIndex) {
                    dockWindow.hoveredCenterInStage = curX + w * 0.5;
                    dockWindow.hoveredIconScale = s;
                }
                restCursor += pitch;
                curX += w;
            }
        }

        dockWindow.currentTotalWidth = Math.max(48, curX);
    }

    readonly property bool menuOpen: contextMenu.isOpen

    function openContextMenuForIndex(idx) {
        if (idx < 0 || idx >= dockModel.count) {
            contextMenu.openForDock(dockPill);
            return;
        }
        const row = dockModel.get(idx);
        const del = iconRepeater.itemAt(idx);
        if (row && del && row.itemType !== "separator") {
            contextMenu.openForItem(row.key, del);
        } else {
            contextMenu.openForDock(dockPill);
        }
    }

    function closeContextMenu() {
        contextMenu.close();
        downloadsPopup.close();
    }

    function openDownloadsPopup() {
        for (let i = 0; i < dockModel.count; i++) {
            const row = dockModel.get(i);
            if (row && row.itemType === "downloads") {
                const del = iconRepeater.itemAt(i);
                downloadsPopup.toggleFor(del || dockPill);
                return;
            }
        }
        downloadsPopup.toggleFor(dockPill);
    }

    function updateHoverFromStageX(xInStage) {
        if (dockWindow.pointerLocked)
            return;
        const totalW = Math.max(1, dockWindow.currentTotalWidth);
        const clamped = Math.max(0, Math.min(totalW, xInStage));

        // Monotonic mapping into rest-space (mathematically 0% feedback oscillation)
        targetRestX = (clamped / totalW) * dockWindow.restContentWidth;

        // Identify exact icon directly under pointer
        let foundIdx = -1;
        for (let i = 0; i < dockModel.count; i++) {
            const row = dockModel.get(i);
            if (!row || row.itemType === "separator")
                continue;
            const del = iconRepeater.itemAt(i);
            if (!del) continue;
            if (xInStage >= del.x && xInStage <= (del.x + del.width)) {
                foundIdx = i;
                dockWindow.hoveredCenterInStage = del.x + del.width * 0.5;
                dockWindow.hoveredIconScale = del.iconScale;
                break;
            }
        }

        hoveredIndex = foundIdx;
        if (foundIdx >= 0) {
            const it = dockModel.get(foundIdx);
            hoveredKey = it.key;
            hoveredName = it.appName;
        } else {
            hoveredKey = "";
        }
    }

    // -------------------------------------------------------------------------
    // Drag & Drop Reorder State (Zero Mid-Drag Model Rebuilds!)
    // -------------------------------------------------------------------------
    property int dragSource: -1
    property int dragTarget: -1
    property string draggingKey: ""
    readonly property bool isDragging: dragSource >= 0

    function reorderOffsetFor(pinnedIdx) {
        if (dragSource < 0 || dragTarget < 0 || pinnedIdx < 0)
            return 0;
        const pitch = dockWindow.slotPitch;
        if (dragSource < dragTarget && pinnedIdx > dragSource && pinnedIdx <= dragTarget)
            return -pitch;
        if (dragSource > dragTarget && pinnedIdx >= dragTarget && pinnedIdx < dragSource)
            return pitch;
        return 0;
    }

    function beginDrag(key, pinnedIdx) {
        dragSource = pinnedIdx;
        dragTarget = pinnedIdx;
        draggingKey = key;
        hoveredKey = "";
        hoveredIndex = -1;
    }

    function updateDrag(centerXInStage) {
        if (dragSource < 0) return;
        const pitch = Math.max(1, dockWindow.slotPitch);
        const maxIdx = Math.max(0, ConfigService.pinnedApps.length - 1);
        dragTarget = Math.max(0, Math.min(maxIdx, Math.floor(centerXInStage / pitch)));
    }

    function finishDrag() {
        const from = dragSource;
        const to = dragTarget;
        dragSource = -1;
        dragTarget = -1;
        draggingKey = "";
        if (from >= 0 && to >= 0 && from !== to) {
            ConfigService.movePinned(from, to);
        }
    }

    // -------------------------------------------------------------------------
    // Precise Input Region Mask (Transparent background NEVER blocks windows!)
    // -------------------------------------------------------------------------
    mask: Region {
        item: dockWindow.dockHidden
            ? (ConfigService.revealOnEdge ? edgeRevealStrip : null)
            : dockHitBox

        Region {
            item: (!dockWindow.dockHidden && ConfigService.revealOnEdge) ? edgeRevealStrip : null
        }
    }

    // -------------------------------------------------------------------------
    // Root Surface Layout
    // -------------------------------------------------------------------------
    Item {
        id: rootContainer
        anchors.fill: parent

        // Thin 4px bottom-edge hot strip to reveal hidden dock (FIXED size!)
        Item {
            id: edgeRevealStrip
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(parent.width, Math.max(dockWindow.restPillWidth + 120, 420))
            height: 4

            HoverHandler {
                onHoveredChanged: {
                    dockWindow.edgeHovered = hovered;
                }
            }
        }

        // FIXED-SIZE input hitbox during hover -> ZERO Wayland set_input_region commits at 240fps!
        Item {
            id: dockHitBox
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            width: Math.min(parent.width, dockWindow.restPillWidth + dockWindow.maxWaveExtraWidth + 24)
            height: dockWindow.maxMagnifiedIcon + ConfigService.bottomMargin + 30

            HoverHandler {
                id: hitBoxHover
                onHoveredChanged: {
                    dockWindow.dockHovered = hovered || dockHoverHandler.hovered;
                }
            }
        }

        // Authentic Apple macOS physical slide-in / slide-out (NO artificial opacity fade!)
        Item {
            id: slideContainer
            anchors.fill: parent

            readonly property real hiddenSlideY: dockPill.height + ConfigService.bottomMargin + 14
            property real slideY: dockWindow.dockHidden ? hiddenSlideY : 0

            Behavior on slideY {
                NumberAnimation {
                    duration: ConfigService.duration(dockWindow.dockHidden ? 230 : 280)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: dockWindow.dockHidden
                        ? [0.40, 0.0, 1.0, 1.0, 1.0, 1.0]
                        : [0.22, 1.0, 0.36, 1.0, 1.0, 1.0]
                }
            }

            visible: slideY < hiddenSlideY - 0.5

            transform: Translate {
                y: slideContainer.slideY
            }

            // -----------------------------------------------------------------
            // Crisp Apple macOS Tooltip (snaps directly over hovered icon)
            // -----------------------------------------------------------------
            Item {
                id: tooltipContainer
                readonly property bool shown: ConfigService.enableTooltips
                    && dockWindow.pointerActive
                    && dockWindow.hoveredIndex >= 0
                    && dockWindow.hoveredKey.length > 0
                    && !dockWindow.isDragging
                    && !contextMenu.isOpen
                    && !dockWindow.dockHidden

                readonly property real hoveredCenterInContainer: interactionBand.x + iconStage.x + dockWindow.hoveredCenterInStage
                readonly property real hoveredScale: dockWindow.hoveredIconScale

                x: Math.max(
                    10,
                    Math.min(rootContainer.width - width - 10, hoveredCenterInContainer - width / 2)
                )

                readonly property real iconExtraHeight: Math.max(0, (hoveredScale - 1.0) * ConfigService.iconSize)
                y: Math.max(4, dockPill.y - iconExtraHeight - height - 13) + (shown ? 0 : 4)

                Behavior on y {
                    NumberAnimation { duration: ConfigService.duration(85); easing.type: Easing.OutQuad }
                }

                width: tooltipPill.width
                height: tooltipPill.height + 6

                opacity: shown ? 1.0 : 0.0
                Behavior on opacity {
                    NumberAnimation { duration: ConfigService.duration(85); easing.type: Easing.OutQuad }
                }

                Rectangle {
                    id: tooltipPill
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: tooltipText.implicitWidth + 20
                    height: tooltipText.implicitHeight + 10
                    radius: 8
                    color: ThemeService.tooltipBg
                    border.width: 1
                    border.color: ThemeService.tooltipBorder

                    Text {
                        id: tooltipText
                        anchors.centerIn: parent
                        text: dockWindow.hoveredName
                        textFormat: Text.PlainText
                        color: ThemeService.textPrimary
                        font.family: ThemeService.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }
                }

                // Subtle downward caret triangle
                Rectangle {
                    anchors.horizontalCenter: tooltipPill.horizontalCenter
                    anchors.top: tooltipPill.bottom
                    anchors.topMargin: -4
                    width: 8
                    height: 8
                    rotation: 45
                    radius: 1.5
                    color: ThemeService.tooltipBg
                    border.width: 1
                    border.color: ThemeService.tooltipBorder
                    z: -1
                }
            }

            // -----------------------------------------------------------------
            // Main Translucent Floating Glass Dock Pill (frame-locked width!)
            // -----------------------------------------------------------------
            Rectangle {
                id: dockPill
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: ConfigService.bottomMargin
                z: 1

                readonly property real padX: 12
                width: Math.max(92, dockWindow.currentTotalWidth + padX * 2)
                height: ConfigService.iconSize + 24

                radius: Math.min(ConfigService.cornerRadius, Math.floor(height / 2))
                color: ThemeService.dockBg
                border.width: ConfigService.borderWidth
                border.color: ThemeService.dockBorder

                // Inner subtle bevel rim (macOS Sonoma/Sequoia glass edge depth)
                Rectangle {
                    visible: ConfigService.enableGlassHighlight && dockPill.height > 20
                    anchors.fill: parent
                    anchors.margins: Math.max(1, Math.ceil(ConfigService.borderWidth))
                    radius: Math.max(0, dockPill.radius - Math.max(1, Math.ceil(ConfigService.borderWidth)))
                    color: "transparent"
                    border.width: 1
                    border.color: ThemeService.isLightPalette
                        ? Qt.rgba(1, 1, 1, 0.45)
                        : Qt.rgba(0, 0, 0, 0.28)
                }

                // Top specular glass highlight rim
                Rectangle {
                    visible: ConfigService.enableGlassHighlight && dockPill.height > 20
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: Math.max(8, dockPill.radius * 0.6)
                    anchors.rightMargin: Math.max(8, dockPill.radius * 0.6)
                    anchors.topMargin: Math.max(1, Math.ceil(ConfigService.borderWidth))
                    height: 1
                    radius: 0.5
                    color: ThemeService.dockHighlightTop
                }

                // Right-click on empty dock background opens Dock menu
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: contextMenu.openForDock(dockPill)
                }
            }

            // -----------------------------------------------------------------
            // Continuous Hover Tracking Zone (FIXED width -> zero hover churn!)
            // -----------------------------------------------------------------
            Item {
                id: interactionBand
                anchors.horizontalCenter: dockPill.horizontalCenter
                anchors.bottom: dockPill.bottom
                width: Math.min(rootContainer.width, dockWindow.restPillWidth + dockWindow.maxWaveExtraWidth + 24)
                height: Math.max(dockPill.height, dockWindow.maxMagnifiedIcon + 26)
                z: 2

                HoverHandler {
                    id: dockHoverHandler
                    onHoveredChanged: {
                        dockWindow.dockHovered = hovered || hitBoxHover.hovered;
                        if (hovered) {
                            const pt = iconStage.mapFromItem(interactionBand, point.position.x, point.position.y);
                            const insidePill = pt.x >= -14 && pt.x <= dockWindow.currentTotalWidth + 14;
                            dockWindow.pointerActive = insidePill;
                            if (insidePill)
                                dockWindow.updateHoverFromStageX(pt.x);
                        } else {
                            dockWindow.pointerActive = false;
                            dockWindow.hoveredKey = "";
                            dockWindow.hoveredIndex = -1;
                        }
                    }
                    onPointChanged: {
                        if (hovered) {
                            const pt = iconStage.mapFromItem(interactionBand, point.position.x, point.position.y);
                            const insidePill = pt.x >= -14 && pt.x <= dockWindow.currentTotalWidth + 14;
                            dockWindow.pointerActive = insidePill;
                            if (insidePill) {
                                dockWindow.updateHoverFromStageX(pt.x);
                            } else {
                                dockWindow.hoveredKey = "";
                                dockWindow.hoveredIndex = -1;
                            }
                        }
                    }
                }

                // Frame-locked Apple Parting-Wave Stage (ZERO Row reflow, ZERO allocations!)
                Item {
                    id: iconStage
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    width: dockWindow.currentTotalWidth
                    height: ConfigService.iconSize + 24

                    Repeater {
                        id: iconRepeater
                        model: dockModel

                        onCountChanged: Qt.callLater(dockWindow.updateWaveFrame)

                        DockIcon {
                            required property int index
                            required property var model

                            itemKey: model.key
                            itemType: model.itemType
                            appId: model.appId
                            pinnedIndex: model.pinnedIndex
                            isPinned: model.isPinned
                            appName: model.appName
                            iconName: model.iconName
                            windowCount: model.windowCount
                            isRunning: model.isRunning
                            isActive: model.isActive
                            isUrgent: model.isUrgent

                            isBeingDragged: dockWindow.isDragging && dockWindow.draggingKey === model.key
                            reorderOffset: dockWindow.reorderOffsetFor(model.pinnedIndex)

                            Component.onCompleted: Qt.callLater(dockWindow.updateWaveFrame)

                            onClicked: k => {
                                const it = AppService.itemByKey(k);
                                if (!it) return;
                                if (it.type === "downloads") {
                                    contextMenu.close();
                                    downloadsPopup.toggleFor(this);
                                } else if (it.type === "trash") {
                                    contextMenu.close();
                                    downloadsPopup.close();
                                    AppService.refreshTrash();
                                    AppService.openTrashFolder();
                                } else {
                                    downloadsPopup.close();
                                    AppService.activateOrLaunch(it);
                                }
                            }

                            onMiddleClicked: k => {
                                const it = AppService.itemByKey(k);
                                if (!it) return;
                                if (it.type === "downloads") {
                                    AppService.openDownloadsFolder();
                                } else if (it.type === "trash") {
                                    AppService.openTrashFolder();
                                } else {
                                    AppService.launchApp(it);
                                }
                            }

                            onRightClicked: (k, targetItem) => {
                                downloadsPopup.close();
                                const it = AppService.itemByKey(k);
                                if (it && it.type === "downloads") AppService.refreshDownloads();
                                if (it && it.type === "trash") AppService.refreshTrash();
                                contextMenu.openForItem(k, targetItem);
                            }

                            onPressStateChanged: p => dockWindow.pointerLocked = p

                            onDragStarted: (k, pIdx) => dockWindow.beginDrag(k, pIdx)
                            onDragMoved: cx => dockWindow.updateDrag(cx)
                            onDragFinished: () => dockWindow.finishDrag()
                        }
                    }
                }

                // Empty state hint if user unpins everything & hides running apps
                Row {
                    visible: dockModel.count === 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.round((dockPill.height - height) / 2)
                    spacing: 8

                    Text {
                        text: "Dock пуст — ПКМ для настроек"
                        textFormat: Text.PlainText
                        color: ThemeService.textSecondary
                        font.family: ThemeService.fontFamily
                        font.pixelSize: 12
                    }
                }
            }
        }

        // Window-level HoverHandler guarantees zero-gap auto-hide reveal handoff
        HoverHandler {
            id: windowPointer
        }
    }

    // -------------------------------------------------------------------------
    // Right-Click Context Menu & Downloads Stack Popups
    // -------------------------------------------------------------------------
    DockContextMenu {
        id: contextMenu
        dockWindow: dockWindow
        onOpenSettingsRequested: {
            ConfigService.settingsStartInPicker = false;
            Qt.callLater(() => { ConfigService.settingsOpen = true; });
        }
        onAddAppRequested: {
            ConfigService.settingsStartInPicker = true;
            Qt.callLater(() => { ConfigService.settingsOpen = true; });
        }
    }

    DownloadsPopup {
        id: downloadsPopup
        dockWindow: dockWindow
    }
}
