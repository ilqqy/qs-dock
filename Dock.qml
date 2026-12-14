import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: dockWindow

    // Screen assigned by shell.qml Variants
    property var targetScreen: null
    required property bool blurEnabled
    screen: targetScreen

    color: "transparent"
    visible: !ConfigService.forceHidden

    // Wayland Layer Shell configuration
    WlrLayershell.namespace: blurEnabled ? "qs-dock" : "qs-dock-plain"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Fullscreen & layer priority
    readonly property bool fullscreenActive: targetScreen
        ? AppService.hasFullscreenOnMonitor(targetScreen.name)
        : false

    // The trigger must still receive pointer events above a fullscreen client.
    WlrLayershell.layer: ConfigService.fullscreenBehavior === "below" ? WlrLayer.Top : WlrLayer.Overlay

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

    readonly property int maxMagnifiedIcon: Math.ceil(iconSize * ConfigService.magnificationScale)

    implicitWidth: targetScreen ? targetScreen.width : 1920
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

    Component.onCompleted: {
        syncDockModel();
        visibilityReady = true;
        evaluateVisibility();
    }

    // -------------------------------------------------------------------------
    // Auto-Hide, Empty-Workspace Reveal, Smart-Hide & Fullscreen State Machine
    // -------------------------------------------------------------------------
    property bool visibilityReady: false
    property bool dockHidden: true

    readonly property real naturalWidth: {
        const _v = dockWindow.modelVersion;
        let w = 0;
        for (let i = 0; i < dockModel.count; i++) {
            const row = dockModel.get(i);
            w += (row && row.itemType === "separator") ? 16 : ConfigService.iconSize + ConfigService.iconSpacing;
        }
        return Math.max(48, w);
    }

    // Reserve room for the cosine wave and the pill padding on each output.
    readonly property real waveBudget: ConfigService.enableMagnification
        ? ConfigService.iconSize * (ConfigService.magnificationScale - 1)
            * (Math.max(1.1, ConfigService.magnificationRadius) + 1) : 0
    readonly property real fitScale: Math.min(1, Math.max(1, implicitWidth - 40) / (naturalWidth + waveBudget))
    readonly property real iconSize: ConfigService.iconSize * fitScale
    readonly property real slotPitch: (ConfigService.iconSize + ConfigService.iconSpacing) * fitScale
    readonly property real sepWidth: 16 * fitScale
    readonly property int restPillHeight: Math.ceil(iconSize) + 24
    readonly property real restContentWidth: naturalWidth * fitScale
    readonly property int restPillWidth: Math.max(96, Math.ceil(restContentWidth) + 24)

    readonly property bool workspaceHasWindows: targetScreen
        ? AppService.hasWindowsOnActiveWorkspace(targetScreen.name)
        : false

    readonly property bool windowOverlapsDock: (ConfigService.smartHide && targetScreen)
        ? AppService.hasWindowOverlap(targetScreen.name, restPillWidth, restPillHeight, ConfigService.bottomMargin)
        : false

    readonly property bool shouldAutoHideNow: {
        if (fullscreenHide)
            return true;
        if (ConfigService.autoHide)
            return true;
        if (ConfigService.hideWhenOccupied && workspaceHasWindows)
            return true;
        if (ConfigService.smartHide && windowOverlapsDock)
            return true;
        return false;
    }

    readonly property bool fullscreenHide: fullscreenActive && ConfigService.fullscreenBehavior === "hide"
    readonly property bool interacting: menuOpen || isDragging || manualReveal.running
    readonly property bool atEdge: ConfigService.revealOnEdge && (fileDrop.containsDrag || (surfaceHover.containsMouse
        && surfaceHover.mouseY >= edgeRevealStrip.y
        && surfaceHover.mouseX >= edgeRevealStrip.x
        && surfaceHover.mouseX < edgeRevealStrip.x + edgeRevealStrip.width))
    // Only the edge can start a reveal. Once open, allow movement up to the icons.
    readonly property bool keepVisible: interacting || atEdge || (!dockHidden && surfaceHover.containsMouse)
    readonly property int revealDelay: ConfigService.showDelayMs
        + (fullscreenHide && ConfigService.showDelayMs > 0 ? 120 : 0)

    function evaluateVisibility() {
        if (!visibilityReady) return;
        if (ConfigService.forceHidden) {
            showTimer.stop();
            hideTimer.stop();
            dockHidden = true;
        } else if (!shouldAutoHideNow || interacting) {
            showTimer.stop();
            hideTimer.stop();
            dockHidden = false;
        } else if (keepVisible) {
            hideTimer.stop();
            if (!dockHidden) return;
            if (revealDelay === 0) dockHidden = false;
            else if (!showTimer.running) showTimer.start();
        } else {
            showTimer.stop();
            if (dockHidden) return;
            if (ConfigService.hideDelayMs === 0) dockHidden = true;
            else if (!hideTimer.running) hideTimer.start();
        }
    }

    function revealManually() {
        manualReveal.restart();
        evaluateVisibility();
    }

    Timer {
        id: manualReveal
        interval: 2000
    }

    Connections {
        target: ConfigService
        function onForceHiddenChanged() {
            if (ConfigService.forceHidden) {
                manualReveal.stop();
                dockWindow.closeContextMenu();
                dockWindow.clearHover();
                dockWindow.finishDrag(false);
                dockWindow.pointerLocked = false;
            }
            dockWindow.evaluateVisibility();
        }
    }

    Timer {
        id: showTimer
        interval: dockWindow.revealDelay
        onTriggered: {
            if (dockWindow.atEdge)
                dockWindow.dockHidden = false;
        }
    }

    Timer {
        id: hideTimer
        interval: ConfigService.hideDelayMs
        onTriggered: {
            if (dockWindow.shouldAutoHideNow && !dockWindow.keepVisible)
                dockWindow.dockHidden = true;
        }
    }

    onDockHiddenChanged: if (dockHidden) clearHover()
    onShouldAutoHideNowChanged: evaluateVisibility()
    onKeepVisibleChanged: evaluateVisibility()
    onInteractingChanged: evaluateVisibility()

    // -------------------------------------------------------------------------
    // Zero-Allocation 240fps Apple macOS Parting-Wave Physics Engine
    //   - ZERO JS array/object allocations per frame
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
    onFitScaleChanged: if (visibilityReady) updateWaveFrame()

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
        const base = iconSize;
        const pitch = slotPitch;
        const gap = pitch - base;
        const maxS = ConfigService.enableMagnification ? ConfigService.magnificationScale : 1;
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

    readonly property bool menuOpen: contextMenu.isOpen || downloadsPopup.isOpen

    function openContextMenuForIndex(idx) {
        downloadsPopup.close();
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
        contextMenu.close();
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

    function clearHover() {
        pointerActive = false;
        hoveredKey = "";
        hoveredName = "";
        hoveredIndex = -1;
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
            hoveredName = "";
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
        clearHover();
    }

    function updateDrag(centerXInStage) {
        if (dragSource < 0) return;
        const pitch = Math.max(1, dockWindow.slotPitch);
        const maxIdx = Math.max(0, ConfigService.pinnedApps.length - 1);
        dragTarget = Math.max(0, Math.min(maxIdx, Math.floor(centerXInStage / pitch)));
    }

    function finishDrag(commit) {
        const from = dragSource;
        const to = dragTarget;
        dragSource = -1;
        dragTarget = -1;
        draggingKey = "";
        if (commit && from >= 0 && to >= 0 && from !== to) {
            ConfigService.movePinned(from, to);
        }
    }

    // -------------------------------------------------------------------------
    // Precise Input Region Mask (Transparent background NEVER blocks windows!)
    // -------------------------------------------------------------------------
    mask: Region {
        id: inputRegion
        item: ConfigService.revealOnEdge && (dockWindow.dockHidden || dockWindow.atEdge)
            ? edgeRevealStrip : null

        Region {
            item: dockWindow.dockHidden ? null : dockHitBox
            radius: Math.round(dockPill.radius)
        }
    }

    // -------------------------------------------------------------------------
    // Root Surface Layout
    // -------------------------------------------------------------------------
    Item {
        id: rootContainer
        anchors.fill: parent

        // Wayland sends drag events instead of normal pointer motion during a drop.
        DropArea {
            id: fileDrop
            anchors.fill: parent
            keys: ["text/uri-list"]
            enabled: ConfigService.showDownloads && !downloadsPopup.draggingFile
            property var targetIcon: null

            function iconAt(x, y) {
                if (dockWindow.dockHidden) return null;
                const pt = iconStage.mapFromItem(fileDrop, x, y);
                const icon = iconStage.childAt(pt.x, pt.y);
                return icon && icon.itemType === "downloads" ? icon : null;
            }

            onEntered: drag => {
                drag.accepted = !!(drag.supportedActions & Qt.CopyAction);
                if (drag.accepted) {
                    drag.action = Qt.CopyAction;
                    targetIcon = iconAt(drag.x, drag.y);
                }
            }
            onPositionChanged: drag => {
                targetIcon = iconAt(drag.x, drag.y);
                drag.action = Qt.CopyAction;
            }
            onExited: targetIcon = null
            onDropped: drop => {
                targetIcon = null;
                if (iconAt(drop.x, drop.y) && (drop.supportedActions & Qt.CopyAction)
                        && AppService.copyToDownloads(drop.urls))
                    drop.accept(Qt.CopyAction);
                else
                    drop.accepted = false;
            }
        }

        // Observe the parent so sibling hover handlers cannot mask the edge.
        MouseArea {
            id: surfaceHover
            anchors.fill: parent
            z: 10
            acceptedButtons: Qt.NoButton
            hoverEnabled: true
            onContainsMouseChanged: {
                if (containsMouse) manualReveal.stop();
                updateIconHover();
            }
            onPositionChanged: updateIconHover()

            function updateIconHover() {
                if (containsMouse && !dockWindow.dockHidden) {
                    const pt = iconStage.mapFromItem(rootContainer, mouseX, mouseY);
                    if (pt.x >= -14 && pt.x <= dockWindow.currentTotalWidth + 14
                        && pt.y <= iconStage.height && pt.y >= iconStage.height - interactionBand.height) {
                        dockWindow.pointerActive = true;
                        dockWindow.updateHoverFromStageX(pt.x);
                        return;
                    }
                }
                dockWindow.clearHover();
            }
        }

        // Leave the corners available for compositor gestures.
        Item {
            id: edgeRevealStrip
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.max(0, parent.width - 16)
            height: 1
        }

        // Match the visible pill, including its animated position.
        Item {
            id: dockHitBox
            x: Math.round(dockPill.x)
            y: Math.round(dockPill.y + slideContainer.slideY)
            width: Math.round(dockPill.width)
            height: dockPill.height
        }

        // Authentic Apple macOS physical slide-in / slide-out (NO artificial opacity fade!)
        Item {
            id: slideContainer
            anchors.fill: parent

            readonly property real hiddenSlideY: dockPill.height + ConfigService.bottomMargin + 14
            property real slideY: dockWindow.dockHidden ? hiddenSlideY : 0

            Behavior on slideY {
                NumberAnimation {
                    duration: ConfigService.duration(dockWindow.dockHidden ? 230 : 150)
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
                    && !dockWindow.menuOpen
                    && !dockWindow.dockHidden

                readonly property real hoveredCenterInContainer: interactionBand.x + iconStage.x + dockWindow.hoveredCenterInStage
                readonly property real hoveredScale: dockWindow.hoveredIconScale

                x: Math.max(
                    10,
                    Math.min(rootContainer.width - width - 10, hoveredCenterInContainer - width / 2)
                )

                readonly property real iconExtraHeight: Math.max(0, (hoveredScale - 1.0) * dockWindow.iconSize)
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
                height: dockWindow.restPillHeight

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
            // Continuous hover tracking above the expanded icons
            // -----------------------------------------------------------------
            Item {
                id: interactionBand
                anchors.horizontalCenter: dockPill.horizontalCenter
                anchors.bottom: dockPill.bottom
                width: dockPill.width
                height: Math.max(dockPill.height, dockWindow.maxMagnifiedIcon + 26)
                z: 2

                // Frame-locked Apple Parting-Wave Stage (ZERO Row reflow, ZERO allocations!)
                Item {
                    id: iconStage
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    width: dockWindow.currentTotalWidth
                    height: dockWindow.restPillHeight

                    Repeater {
                        id: iconRepeater
                        model: dockModel

                        onCountChanged: Qt.callLater(dockWindow.updateWaveFrame)

                        DockIcon {
                            id: dockIcon
                            required property int index
                            required property var model

                            itemKey: model.key
                            baseSize: dockWindow.iconSize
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

                            Rectangle {
                                visible: fileDrop.targetIcon === dockIcon
                                anchors.fill: parent
                                radius: 10
                                color: ThemeService.withAlpha(ThemeService.accent, 0.18)
                                border.color: ThemeService.accent
                                border.width: 2
                            }

                            // Only magnified icons extend the input area above the pill.
                            Region {
                                id: iconTip
                                height: dockWindow.dockHidden ? 0
                                    : Math.max(0, Math.ceil(dockIcon.renderedSize + 13 - dockPill.height))
                                width: height > 0 ? Math.ceil(dockIcon.renderedSize) : 0
                                x: height > 0 ? Math.round(interactionBand.x + iconStage.x
                                    + dockIcon.x + (dockIcon.width - width) / 2) : 0
                                y: height > 0 ? dockHitBox.y - height : 0
                            }
                            Component.onCompleted: {
                                inputRegion.regions.push(iconTip);
                                Qt.callLater(dockWindow.updateWaveFrame);
                            }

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
                            onDragFinished: commit => dockWindow.finishDrag(commit)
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
