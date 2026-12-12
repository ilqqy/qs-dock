import QtQuick
import Quickshell

Item {
    id: root

    // Model fields passed from Dock's ListModel
    property string itemKey: ""
    property string itemType: "desktop"
    property string appId: ""
    property int pinnedIndex: -1
    property bool isPinned: false
    property string appName: ""
    property string iconName: ""
    property int windowCount: 0
    property bool isRunning: false
    property bool isActive: false
    property bool isUrgent: false

    // Direct frame-locked spring physics properties updated imperatively by Dock.qml (0 allocations!)
    property real iconScale: 1.0
    property real iconScaleVel: 0.0
    property real slotFactor: 1.0
    property real slotVel: 0.0
    property real layoutShiftX: 0.0
    property real layoutShiftVel: 0.0
    property bool isDragMode: false
    property bool isBeingDragged: false
    property real reorderOffset: 0

    // Callbacks / signals
    signal clicked(string key)
    signal rightClicked(string key, Item anchorItem)
    signal middleClicked(string key)
    signal pressStateChanged(bool pressed)
    signal dragStarted(string key, int pinnedIdx)
    signal dragMoved(real centerInStage)
    signal dragFinished()

    readonly property bool isSeparator: root.itemType === "separator"
    readonly property real baseSize: ConfigService.iconSize
    property bool dragActive: false
    property real dragOffset: 0
    readonly property real renderedSize: root.baseSize * root.iconScale

    // Smooth entry progress when apps are added
    property real revealProgress: 0.0
    Component.onCompleted: revealProgress = 1.0

    Behavior on revealProgress {
        NumberAnimation {
            duration: ConfigService.duration(240)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: ConfigService.easeShowCurve
        }
    }

    // Apple spring sibling slide during Drag & Drop (disabled on drop so FLIP handles settle)
    Behavior on reorderOffset {
        enabled: root.isDragMode
        NumberAnimation {
            duration: ConfigService.duration(220)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: ConfigService.easeShowCurve
        }
    }

    // Smooth lift & subtle scale when dragging a pinned icon
    property real dragLift: root.dragActive ? 7.0 : 0.0
    Behavior on dragLift {
        NumberAnimation {
            duration: ConfigService.duration(170)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: ConfigService.easeShowCurve
        }
    }

    property real dragScale: root.dragActive ? 1.07 : 1.0
    Behavior on dragScale {
        NumberAnimation {
            duration: ConfigService.duration(170)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: ConfigService.easeShowCurve
        }
    }

    // Exact macOS click press feedback (subtle darken + gentle micro-compress)
    property bool isPressed: false
    property real pressScale: isPressed ? 0.92 : 1.0
    Behavior on pressScale {
        NumberAnimation {
            duration: ConfigService.duration(110)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: ConfigService.easeShowCurve
        }
    }

    // -------------------------------------------------------------------------
    // Authentic Apple macOS Launch Bounce (gravity parabolas + subtle squash)
    // -------------------------------------------------------------------------
    property real bounceOffsetY: 0.0
    property real bounceScaleX: 1.0
    property real bounceScaleY: 1.0

    SequentialAnimation {
        id: bounceAnim
        running: false

        // Hop 1: anticipate squash -> launch high
        ParallelAnimation {
            NumberAnimation { target: root; property: "bounceScaleX"; to: 1.07; duration: ConfigService.duration(60); easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "bounceScaleY"; to: 0.91; duration: ConfigService.duration(60); easing.type: Easing.OutCubic }
        }
        ParallelAnimation {
            NumberAnimation { target: root; property: "bounceScaleX"; to: 0.96; duration: ConfigService.duration(95); easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "bounceScaleY"; to: 1.05; duration: ConfigService.duration(95); easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "bounceOffsetY"; to: -Math.round(root.baseSize * 0.52); duration: ConfigService.duration(215); easing.type: Easing.OutQuad }
        }
        ParallelAnimation {
            NumberAnimation { target: root; property: "bounceScaleX"; to: 1.0; duration: ConfigService.duration(130); easing.type: Easing.InOutQuad }
            NumberAnimation { target: root; property: "bounceScaleY"; to: 1.0; duration: ConfigService.duration(130); easing.type: Easing.InOutQuad }
            NumberAnimation { target: root; property: "bounceOffsetY"; to: 0; duration: ConfigService.duration(205); easing.type: Easing.InQuad }
        }

        // Landing 1 squash -> Hop 2
        ParallelAnimation {
            NumberAnimation { target: root; property: "bounceScaleX"; to: 1.05; duration: ConfigService.duration(52); easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "bounceScaleY"; to: 0.94; duration: ConfigService.duration(52); easing.type: Easing.OutCubic }
        }
        ParallelAnimation {
            NumberAnimation { target: root; property: "bounceScaleX"; to: 0.985; duration: ConfigService.duration(85); easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "bounceScaleY"; to: 1.025; duration: ConfigService.duration(85); easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "bounceOffsetY"; to: -Math.round(root.baseSize * 0.30); duration: ConfigService.duration(170); easing.type: Easing.OutQuad }
        }
        ParallelAnimation {
            NumberAnimation { target: root; property: "bounceScaleX"; to: 1.0; duration: ConfigService.duration(110); easing.type: Easing.InOutQuad }
            NumberAnimation { target: root; property: "bounceScaleY"; to: 1.0; duration: ConfigService.duration(110); easing.type: Easing.InOutQuad }
            NumberAnimation { target: root; property: "bounceOffsetY"; to: 0; duration: ConfigService.duration(165); easing.type: Easing.InQuad }
        }

        // Landing 2 soft settle -> Hop 3
        ParallelAnimation {
            NumberAnimation { target: root; property: "bounceScaleX"; to: 1.03; duration: ConfigService.duration(44); easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "bounceScaleY"; to: 0.97; duration: ConfigService.duration(44); easing.type: Easing.OutCubic }
        }
        ParallelAnimation {
            NumberAnimation { target: root; property: "bounceScaleX"; to: 1.0; duration: ConfigService.duration(80); easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "bounceScaleY"; to: 1.0; duration: ConfigService.duration(80); easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "bounceOffsetY"; to: -Math.round(root.baseSize * 0.12); duration: ConfigService.duration(120); easing.type: Easing.OutQuad }
        }
        NumberAnimation { target: root; property: "bounceOffsetY"; to: 0; duration: ConfigService.duration(115); easing.type: Easing.InQuad }
    }

    Connections {
        target: AppService
        function onAppLaunching(key) {
            if (key === root.itemKey && ConfigService.enableLaunchBounce && !root.isSeparator) {
                bounceAnim.restart();
            }
        }
    }

    // Frame-locked geometry set directly by Dock.updateWaveFrame() (0 binding churn!)
    y: 0
    width: root.isSeparator ? 16 : (root.baseSize + ConfigService.iconSpacing)
    height: root.baseSize + 24

    opacity: root.revealProgress
    z: (root.dragActive || root.isBeingDragged)
        ? 200
        : (root.iconScale > 1.01 ? Math.round(root.iconScale * 100) : 1)

    transform: Translate {
        x: root.dragOffset + root.reorderOffset + root.layoutShiftX
    }

    // -------------------------------------------------------------------------
    // Separator visual (authentic thin macOS hairline divider)
    // -------------------------------------------------------------------------
    Rectangle {
        visible: root.isSeparator
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 15
        width: 1
        height: Math.round(root.baseSize * 0.72)
        radius: 0.5
        color: ThemeService.divider
    }

    // -------------------------------------------------------------------------
    // Application Icon Container (rises smoothly from bottom dock baseline!)
    // -------------------------------------------------------------------------
    Item {
        id: iconHolder
        visible: !root.isSeparator

        width: root.baseSize
        height: root.baseSize
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 13

        transformOrigin: Item.Bottom
        scale: root.iconScale * root.pressScale * root.dragScale * root.revealProgress

        // Pure GPU transforms for bounce & drag lift (zero anchor reflow per frame!)
        transform: [
            Scale {
                origin.x: iconHolder.width / 2
                origin.y: iconHolder.height
                xScale: root.bounceScaleX
                yScale: root.bounceScaleY
            },
            Translate {
                y: root.bounceOffsetY - root.dragLift
            }
        ]

        readonly property string resolvedIcon: AppService.iconSourceFor(root.iconName)
        readonly property bool iconMissing: resolvedIcon === "" || iconImage.status === Image.Error

        // Original application icon — NEVER recolored, fixed high-res sourceSize
        // so 240Hz magnification uses pure GPU scaling with zero re-rasterization
        Image {
            id: iconImage
            anchors.fill: parent
            source: iconHolder.resolvedIcon
            sourceSize: Qt.size(192, 192)
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            asynchronous: true
            visible: !iconHolder.iconMissing
            opacity: status === Image.Ready ? (root.isPressed ? 0.72 : 1.0) : 0.0

            Behavior on opacity {
                NumberAnimation { duration: ConfigService.duration(110); easing.type: Easing.OutCubic }
            }
        }

        // Elegant squircle letter fallback tile when an app lacks an icon
        Rectangle {
            visible: iconHolder.iconMissing
            anchors.fill: parent
            anchors.margins: Math.max(2, width * 0.06)
            radius: width * 0.24
            color: ThemeService.fallbackTileBg
            border.width: 1
            border.color: ThemeService.dockBorder
            opacity: root.isPressed ? 0.72 : 1.0

            Behavior on opacity {
                NumberAnimation { duration: ConfigService.duration(110); easing.type: Easing.OutCubic }
            }

            Text {
                anchors.centerIn: parent
                text: (root.appName.trim().charAt(0) || "?").toUpperCase()
                textFormat: Text.PlainText
                color: ThemeService.textPrimary
                font.family: ThemeService.fontFamily
                font.pixelSize: Math.max(12, Math.round(parent.height * 0.44))
                font.weight: Font.DemiBold
            }
        }
    }

    // -------------------------------------------------------------------------
    // Running & Active Application Indicator (crisp macOS dot)
    // -------------------------------------------------------------------------
    Row {
        id: indicatorRow
        visible: !root.isSeparator && ConfigService.enableRunningIndicators && opacity > 0.01
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        spacing: 3

        opacity: root.isRunning ? 1.0 : 0.0
        scale: root.isRunning ? 1.0 : 0.45
        Behavior on opacity {
            NumberAnimation {
                duration: ConfigService.duration(200)
                easing.type: Easing.OutCubic
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: ConfigService.duration(220)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: ConfigService.easePopupOpenCurve
            }
        }

        Repeater {
            model: Math.min(3, Math.max(1, root.windowCount))

            Rectangle {
                required property int index
                readonly property bool showWideActive: root.isActive && root.windowCount === 1
                width: showWideActive ? 10 : (root.isActive && index === 0 ? 6 : 4)
                height: 4
                radius: 2
                color: root.isUrgent
                    ? ThemeService.danger
                    : (root.isActive ? ThemeService.indicatorActive : ThemeService.indicatorRunning)

                Behavior on width {
                    NumberAnimation {
                        duration: ConfigService.duration(210)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: ConfigService.easeShowCurve
                    }
                }
                Behavior on color {
                    ColorAnimation { duration: ConfigService.duration(200); easing.type: Easing.OutCubic }
                }
            }
        }
    }

    // -------------------------------------------------------------------------
    // Rock-Solid MouseArea: 100% Reliable Clicks (LMB/RMB/MMB) + Drag & Drop
    //   - RMB & MMB fire immediately on press (never lost to micro-jitter!)
    //   - LMB freezes wave during press and tolerates slight hand motion (<14px)
    //     so clicks NEVER get dropped mid-slide or mid-magnification
    // -------------------------------------------------------------------------
    MouseArea {
        id: hitZone
        visible: !root.isSeparator
        anchors.fill: parent
        anchors.topMargin: -Math.max(0, Math.ceil(root.baseSize * Math.max(0, ConfigService.magnificationScale - 1.0)) + 14)
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        hoverEnabled: false
        preventStealing: true
        cursorShape: root.dragActive ? Qt.ClosedHandCursor : Qt.PointingHandCursor

        property real pressSceneX: 0
        property real pressSceneY: 0
        property real dragOriginCenter: 0

        onPressed: mouse => {
            if (mouse.button === Qt.RightButton) {
                root.rightClicked(root.itemKey, iconHolder);
                return;
            }
            if (mouse.button === Qt.MiddleButton) {
                root.middleClicked(root.itemKey);
                return;
            }
            if (mouse.button === Qt.LeftButton) {
                const pt = mapToItem(null, mouse.x, mouse.y);
                pressSceneX = pt.x;
                pressSceneY = pt.y;
                dragOriginCenter = root.x + root.width / 2;
                root.dragActive = false;
                root.dragOffset = 0;
                root.isPressed = true;
                root.pressStateChanged(true);
            }
        }

        onPositionChanged: mouse => {
            if (!(mouse.buttons & Qt.LeftButton))
                return;
            if (!root.isPinned || root.pinnedIndex < 0)
                return;
            const pt = mapToItem(null, mouse.x, mouse.y);
            const dx = pt.x - pressSceneX;
            if (!root.dragActive && Math.abs(dx) > 14) {
                root.dragActive = true;
                root.isPressed = false;
                root.dragStarted(root.itemKey, root.pinnedIndex);
            }
            if (root.dragActive) {
                root.dragOffset = dx;
                root.dragMoved(dragOriginCenter + dx);
            }
        }

        onReleased: mouse => {
            if (mouse.button !== Qt.LeftButton)
                return;
            const wasDragging = root.dragActive;
            root.isPressed = false;
            root.dragActive = false;
            root.pressStateChanged(false);

            if (wasDragging) {
                // Keep dragOffset intact until Dock.finishDrag() snapshots visual position for FLIP
                root.dragFinished();
                return;
            }
            root.dragOffset = 0;

            const pt = mapToItem(null, mouse.x, mouse.y);
            if (Math.abs(pt.x - pressSceneX) < 42 && Math.abs(pt.y - pressSceneY) < 64) {
                root.clicked(root.itemKey);
            }
        }

        onCanceled: {
            const wasDragging = root.dragActive;
            root.isPressed = false;
            root.dragActive = false;
            root.pressStateChanged(false);
            if (wasDragging)
                root.dragFinished();
            else
                root.dragOffset = 0;
        }
    }
}
