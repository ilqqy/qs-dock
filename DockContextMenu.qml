import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: popup

    property var dockWindow: null
    property Item anchorTarget: null
    property string itemKey: ""
    property bool dockMenuOnly: false
    property int menuLeftMargin: 0
    property int menuBottomMargin: 96

    readonly property var itemData: itemKey.length > 0 ? AppService.itemByKey(itemKey) : null
    readonly property bool isDownloads: itemData !== null && itemData.type === "downloads"
    readonly property bool isTrash: itemData !== null && itemData.type === "trash"
    readonly property bool isRegularApp: itemData !== null && !isDownloads && !isTrash
    readonly property var openWindows: (itemData && itemData.windows) ? itemData.windows : []
    readonly property int animPad: 10
    property bool isOpen: false

    signal openSettingsRequested()
    signal addAppRequested()

    function computePosition(targetItem) {
        if (!dockWindow || !dockWindow.targetScreen)
            return;
        const scrW = dockWindow.targetScreen.width;
        const dockScreenX = Math.round((scrW - dockWindow.width) / 2);
        let centerInDock = dockWindow.width / 2;
        if (targetItem && dockWindow.contentItem) {
            const pt = dockWindow.contentItem.mapFromItem(targetItem, targetItem.width / 2, 0);
            centerInDock = pt.x;
        }
        const cardW = 252;
        const rawLeft = Math.round(dockScreenX + centerInDock - cardW / 2) - popup.animPad;
        popup.menuLeftMargin = Math.max(12 - popup.animPad, Math.min(scrW - cardW - 12 - popup.animPad, rawLeft));
        popup.menuBottomMargin = Math.max(0, ConfigService.iconSize + 24 + ConfigService.bottomMargin + 14 - popup.animPad);
    }

    function _playOpenAnimation() {
        closeAnim.stop();
        const wasVisible = visible;
        isOpen = true;
        visible = true;
        if (!wasVisible) {
            card.scale = 0.90;
            card.opacity = 0.0;
            card.slideOffsetY = 10;
        }
        openAnim.restart();
    }

    function openForItem(key, targetItem) {
        dockMenuOnly = false;
        itemKey = key;
        anchorTarget = targetItem;
        computePosition(targetItem);
        _playOpenAnimation();
    }

    function openForDock(targetItem) {
        dockMenuOnly = true;
        itemKey = "";
        anchorTarget = targetItem;
        computePosition(targetItem);
        _playOpenAnimation();
    }

    function close() {
        if (!isOpen && !visible)
            return;
        isOpen = false;
        openAnim.stop();
        if (visible)
            closeAnim.restart();
    }

    screen: dockWindow ? dockWindow.targetScreen : null
    visible: false
    color: "transparent"

    WlrLayershell.namespace: "qs-dock-menu"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: popup.isOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0

    anchors {
        bottom: true
        left: true
    }

    margins {
        left: popup.menuLeftMargin
        bottom: popup.menuBottomMargin
    }

    implicitWidth: 252 + animPad * 2
    implicitHeight: Math.max(60, menuColumn.implicitHeight) + animPad * 2

    // Native HyprlandFocusGrab on PanelWindow (100% reliable, never steals clicks inside menu!)
    HyprlandFocusGrab {
        windows: [popup]
        active: popup.isOpen
        onCleared: popup.close()
    }

    // iOS frosted surface harmonized with Pywal + Hyprland blur
    readonly property color iosSurface: ThemeService.isLightPalette
        ? ThemeService.withAlpha(ThemeService.mix(ThemeService.rawBg, Qt.color("#ffffff"), 0.55), 0.80)
        : ThemeService.withAlpha(ThemeService.mix(ThemeService.rawBg, Qt.color("#1c1c1e"), 0.52), 0.80)

    readonly property color iosSeparator: ThemeService.isLightPalette
        ? Qt.rgba(0, 0, 0, 0.09)
        : Qt.rgba(1, 1, 1, 0.10)

    readonly property color iosGroupGap: ThemeService.isLightPalette
        ? Qt.rgba(0, 0, 0, 0.06)
        : Qt.rgba(0, 0, 0, 0.34)

    readonly property color iosRowHover: ThemeService.isLightPalette
        ? Qt.rgba(0, 0, 0, 0.07)
        : Qt.rgba(1, 1, 1, 0.11)

    readonly property color iosBorderOuter: ThemeService.isLightPalette
        ? Qt.rgba(0, 0, 0, 0.10)
        : Qt.rgba(1, 1, 1, 0.16)

    readonly property color iosDanger: ThemeService.isLightPalette
        ? Qt.color("#ff3b30")
        : Qt.color("#ff453a")

    // iOS UIContextMenu container with smooth pop-in & pop-out animations
    Rectangle {
        id: card
        anchors.fill: parent
        anchors.margins: popup.animPad
        radius: 16
        color: popup.iosSurface
        border.width: 1
        border.color: popup.iosBorderOuter
        clip: true

        // Subtle inner top specular glass rim
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 1
            height: 1
            color: ThemeService.isLightPalette
                ? Qt.rgba(1, 1, 1, 0.70)
                : Qt.rgba(1, 1, 1, 0.14)
            z: 5
        }

        property real slideOffsetY: 10
        scale: 0.90
        opacity: 0.0
        transformOrigin: Item.Bottom
        transform: Translate { y: card.slideOffsetY }

        ParallelAnimation {
            id: openAnim
            NumberAnimation {
                target: card
                property: "scale"
                to: 1.0
                duration: ConfigService.duration(220)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: ConfigService.easePopupOpenCurve
            }
            NumberAnimation {
                target: card
                property: "slideOffsetY"
                to: 0
                duration: ConfigService.duration(220)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: ConfigService.easeShowCurve
            }
            NumberAnimation {
                target: card
                property: "opacity"
                to: 1.0
                duration: ConfigService.duration(140)
                easing.type: Easing.OutCubic
            }
        }

        ParallelAnimation {
            id: closeAnim
            NumberAnimation {
                target: card
                property: "scale"
                to: 0.92
                duration: ConfigService.duration(145)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: ConfigService.easeHideCurve
            }
            NumberAnimation {
                target: card
                property: "slideOffsetY"
                to: 8
                duration: ConfigService.duration(145)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: ConfigService.easeHideCurve
            }
            NumberAnimation {
                target: card
                property: "opacity"
                to: 0.0
                duration: ConfigService.duration(125)
                easing.type: Easing.OutCubic
            }
            onFinished: {
                if (!popup.isOpen)
                    popup.visible = false;
            }
        }

        Item {
            focus: popup.isOpen
            Keys.onEscapePressed: popup.close()
        }

        ColumnLayout {
            id: menuColumn
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: 0

            // -----------------------------------------------------------------
            // Compact iOS App Header (clean icon + title + subtle window count)
            // -----------------------------------------------------------------
            Item {
                visible: !popup.dockMenuOnly && popup.itemData !== null
                Layout.fillWidth: true
                implicitHeight: 50

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 11

                    Image {
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        source: popup.itemData ? AppService.iconSourceFor(popup.itemData.icon) : ""
                        sourceSize: Qt.size(64, 64)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        visible: source !== "" && status !== Image.Error
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: popup.itemData ? popup.itemData.name : ""
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: ThemeService.textPrimary
                            font.family: ThemeService.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }

                        Text {
                            Layout.fillWidth: true
                            text: {
                                if (popup.isDownloads) {
                                    return AppService.downloadsTotalCount === 0
                                        ? "Папка пуста"
                                        : (AppService.downloadsTotalCount + " файлов в ~/Downloads");
                                }
                                if (popup.isTrash) {
                                    if (AppService.trashCount === 0) return "Корзина пуста";
                                    return AppService.trashCount + " эл." + (AppService.trashSizeText ? (" · " + AppService.trashSizeText) : "");
                                }
                                const c = popup.openWindows.length;
                                if (c === 0) return "Не запущено";
                                if (c === 1) return "1 открытое окно";
                                return c + " открытых окна";
                            }
                            textFormat: Text.PlainText
                            color: ThemeService.textMuted
                            font.family: ThemeService.fontFamily
                            font.pixelSize: 11
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // Open Windows Section (switch or dismiss individual windows)
            // -----------------------------------------------------------------
            IosHairline {
                visible: !popup.dockMenuOnly && popup.openWindows.length > 0
            }

            Repeater {
                model: (!popup.dockMenuOnly && popup.openWindows) ? popup.openWindows : []

                ColumnLayout {
                    id: winItem
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    spacing: 0

                    IosHairline { visible: winItem.index > 0 }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 38
                        color: winMouse.containsMouse ? popup.iosRowHover : "transparent"

                        Behavior on color { ColorAnimation { duration: ConfigService.duration(100); easing.type: Easing.OutCubic } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 12
                            spacing: 8

                            Rectangle {
                                width: 6
                                height: 6
                                radius: 3
                                color: winItem.modelData.active ? ThemeService.accent : ThemeService.textMuted
                            }

                            Text {
                                Layout.fillWidth: true
                                text: winItem.modelData.title || (popup.itemData ? popup.itemData.name : "Окно")
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: ThemeService.textPrimary
                                font.family: ThemeService.fontFamily
                                font.pixelSize: 13
                                font.weight: winItem.modelData.active ? Font.Medium : Font.Normal
                            }

                            Text {
                                visible: winItem.modelData.workspaceName && winItem.modelData.workspaceName.length > 0
                                text: winItem.modelData.workspaceName.replace(/^special:/, "★ ")
                                textFormat: Text.PlainText
                                color: ThemeService.textMuted
                                font.family: ThemeService.fontFamily
                                font.pixelSize: 11
                            }

                            Item {
                                width: 22
                                height: 22

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 11
                                    color: closeWinMouse.containsMouse
                                        ? ThemeService.withAlpha(popup.iosDanger, 0.18)
                                        : "transparent"
                                }

                                SfIcon {
                                    anchors.centerIn: parent
                                    size: 12
                                    iconName: "xmark"
                                    strokeColor: closeWinMouse.containsMouse ? popup.iosDanger : ThemeService.textMuted
                                }

                                MouseArea {
                                    id: closeWinMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mouse => {
                                        mouse.accepted = true;
                                        AppService.closeWindow(winItem.modelData.address);
                                        popup.close();
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: winMouse
                            anchors.fill: parent
                            anchors.rightMargin: 34
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                AppService.focusWindow(winItem.modelData.address);
                                popup.close();
                            }
                        }
                    }
                }
            }

            // Thick iOS section separator before App Actions
            IosSectionBreak {
                visible: !popup.dockMenuOnly && popup.itemData !== null
            }

            // -----------------------------------------------------------------
            // Downloads Utility Actions
            // -----------------------------------------------------------------
            IosMenuRow {
                visible: !popup.dockMenuOnly && popup.isDownloads
                label: "Открыть папку Загрузки"
                iconName: "folder"
                onTriggered: {
                    AppService.openDownloadsFolder();
                    popup.close();
                }
            }

            IosHairline { visible: !popup.dockMenuOnly && popup.isDownloads }

            IosMenuRow {
                visible: !popup.dockMenuOnly && popup.isDownloads
                label: "Обновить список"
                iconName: "sparkles"
                onTriggered: {
                    AppService.refreshDownloads();
                    popup.close();
                }
            }

            IosHairline { visible: !popup.dockMenuOnly && popup.isDownloads }

            IosMenuRow {
                visible: !popup.dockMenuOnly && popup.isDownloads
                label: "Скрыть из Dock"
                iconName: "pin.slash"
                onTriggered: {
                    ConfigService.showDownloads = false;
                    popup.close();
                }
            }

            // -----------------------------------------------------------------
            // Trash Utility Actions
            // -----------------------------------------------------------------
            IosMenuRow {
                visible: !popup.dockMenuOnly && popup.isTrash
                label: "Открыть Корзину"
                iconName: "folder"
                onTriggered: {
                    AppService.openTrashFolder();
                    popup.close();
                }
            }

            IosHairline { visible: !popup.dockMenuOnly && popup.isTrash && AppService.trashCount > 0 }

            IosMenuRow {
                visible: !popup.dockMenuOnly && popup.isTrash && AppService.trashCount > 0
                label: "Очистить корзину"
                iconName: "trash"
                destructive: true
                onTriggered: {
                    AppService.emptyTrash();
                    popup.close();
                }
            }

            IosHairline { visible: !popup.dockMenuOnly && popup.isTrash }

            IosMenuRow {
                visible: !popup.dockMenuOnly && popup.isTrash
                label: "Скрыть из Dock"
                iconName: "pin.slash"
                onTriggered: {
                    ConfigService.showTrash = false;
                    popup.close();
                }
            }

            // -----------------------------------------------------------------
            // Primary App Actions (Text Left, SF-style Vector Icon Right!)
            // -----------------------------------------------------------------
            IosMenuRow {
                visible: !popup.dockMenuOnly && popup.isRegularApp
                label: popup.openWindows.length > 0 ? "Новое окно" : "Открыть"
                iconName: "plus.square"
                onTriggered: {
                    if (popup.itemData)
                        AppService.launchApp(popup.itemData);
                    popup.close();
                }
            }

            IosHairline {
                visible: !popup.dockMenuOnly && popup.isRegularApp
            }

            IosMenuRow {
                visible: !popup.dockMenuOnly && popup.isRegularApp
                label: (popup.itemData && popup.itemData.pinned) ? "Открепить из Dock" : "Закрепить в Dock"
                iconName: (popup.itemData && popup.itemData.pinned) ? "pin.slash" : "pin"
                onTriggered: {
                    if (popup.itemData)
                        AppService.togglePin(popup.itemData);
                    popup.close();
                }
            }

            IosHairline {
                visible: !popup.dockMenuOnly && popup.isRegularApp && popup.openWindows.length > 0
            }

            IosMenuRow {
                visible: !popup.dockMenuOnly && popup.isRegularApp && popup.openWindows.length > 0
                label: popup.openWindows.length > 1
                    ? ("Закрыть все окна (" + popup.openWindows.length + ")")
                    : "Закрыть окно"
                iconName: "xmark.circle"
                destructive: true
                onTriggered: {
                    if (popup.itemData)
                        AppService.closeAllWindows(popup.itemData);
                    popup.close();
                }
            }

            // Thick iOS section separator before Dock Controls
            IosSectionBreak {
                visible: !popup.dockMenuOnly
            }

            // -----------------------------------------------------------------
            // Dock Actions Section
            // -----------------------------------------------------------------
            IosMenuRow {
                label: "Добавить приложение"
                iconName: "plus.circle"
                onTriggered: {
                    popup.close();
                    popup.addAppRequested();
                }
            }

            IosHairline { visible: popup.dockMenuOnly }

            IosMenuRow {
                visible: popup.dockMenuOnly
                label: "Обновить палитру Pywal"
                iconName: "sparkles"
                onTriggered: {
                    ThemeService.reloadPywal();
                    popup.close();
                }
            }

            IosHairline {}

            IosMenuRow {
                label: "Настройки Dock"
                iconName: "sliders"
                onTriggered: {
                    popup.close();
                    popup.openSettingsRequested();
                }
            }
        }
    }

    // =========================================================================
    // iOS UIContextMenu Building Blocks
    // =========================================================================
    component IosHairline: Rectangle {
        Layout.fillWidth: true
        height: 1
        color: popup.iosSeparator
    }

    component IosSectionBreak: Rectangle {
        Layout.fillWidth: true
        height: 7
        color: popup.iosGroupGap
    }

    component IosMenuRow: Rectangle {
        id: row
        property string label: ""
        property string iconName: ""
        property bool destructive: false
        signal triggered()

        Layout.fillWidth: true
        implicitHeight: 42
        color: rowMouse.containsMouse ? popup.iosRowHover : "transparent"

        Behavior on color { ColorAnimation { duration: ConfigService.duration(100); easing.type: Easing.OutCubic } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 12

            Text {
                Layout.fillWidth: true
                text: row.label
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: row.destructive ? popup.iosDanger : ThemeService.textPrimary
                font.family: ThemeService.fontFamily
                font.pixelSize: 14
                font.weight: Font.Normal
            }

            SfIcon {
                size: 17
                iconName: row.iconName
                strokeColor: row.destructive ? popup.iosDanger : ThemeService.textPrimary
                opacity: row.destructive ? 0.95 : 0.85
            }
        }

        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            onClicked: row.triggered()
        }
    }

    // Crisp vector SF-Symbols-inspired icon renderer (no ugly Unicode glyphs!)
    component SfIcon: Canvas {
        id: ic
        property string iconName: ""
        property real size: 17
        property color strokeColor: ThemeService.textPrimary

        width: size
        height: size
        antialiasing: true

        onIconNameChanged: requestPaint()
        onStrokeColorChanged: requestPaint()
        onWidthChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const w = width;
            const h = height;
            const cx = w / 2;
            const cy = h / 2;
            ctx.strokeStyle = ic.strokeColor;
            ctx.fillStyle = ic.strokeColor;
            ctx.lineWidth = Math.max(1.4, w * 0.095);
            ctx.lineCap = "round";
            ctx.lineJoin = "round";

            function roundRectPath(x, y, rw, rh, r) {
                ctx.beginPath();
                ctx.moveTo(x + r, y);
                ctx.lineTo(x + rw - r, y);
                ctx.quadraticCurveTo(x + rw, y, x + rw, y + r);
                ctx.lineTo(x + rw, y + rh - r);
                ctx.quadraticCurveTo(x + rw, y + rh, x + rw - r, y + rh);
                ctx.lineTo(x + r, y + rh);
                ctx.quadraticCurveTo(x, y + rh, x, y + rh - r);
                ctx.lineTo(x, y + r);
                ctx.quadraticCurveTo(x, y, x + r, y);
                ctx.closePath();
            }

            if (iconName === "plus.square") {
                roundRectPath(w * 0.14, h * 0.14, w * 0.72, h * 0.72, w * 0.18);
                ctx.stroke();
                ctx.beginPath();
                ctx.moveTo(cx, h * 0.34);
                ctx.lineTo(cx, h * 0.66);
                ctx.moveTo(w * 0.34, cy);
                ctx.lineTo(w * 0.66, cy);
                ctx.stroke();
            } else if (iconName === "plus.circle") {
                ctx.beginPath();
                ctx.arc(cx, cy, w * 0.38, 0, Math.PI * 2);
                ctx.stroke();
                ctx.beginPath();
                ctx.moveTo(cx, h * 0.33);
                ctx.lineTo(cx, h * 0.67);
                ctx.moveTo(w * 0.33, cy);
                ctx.lineTo(w * 0.67, cy);
                ctx.stroke();
            } else if (iconName === "xmark.circle") {
                ctx.beginPath();
                ctx.arc(cx, cy, w * 0.38, 0, Math.PI * 2);
                ctx.stroke();
                ctx.beginPath();
                ctx.moveTo(w * 0.37, h * 0.37);
                ctx.lineTo(w * 0.63, h * 0.63);
                ctx.moveTo(w * 0.63, h * 0.37);
                ctx.lineTo(w * 0.37, h * 0.63);
                ctx.stroke();
            } else if (iconName === "xmark") {
                ctx.beginPath();
                ctx.moveTo(w * 0.25, h * 0.25);
                ctx.lineTo(w * 0.75, h * 0.75);
                ctx.moveTo(w * 0.75, h * 0.25);
                ctx.lineTo(w * 0.25, h * 0.75);
                ctx.stroke();
            } else if (iconName === "pin" || iconName === "pin.slash") {
                // Angled SF-style thumbtack pin
                ctx.beginPath();
                ctx.moveTo(w * 0.56, h * 0.16);
                ctx.lineTo(w * 0.84, h * 0.44);
                ctx.moveTo(w * 0.62, h * 0.24);
                ctx.lineTo(w * 0.44, h * 0.44);
                ctx.lineTo(w * 0.30, h * 0.48);
                ctx.lineTo(w * 0.52, h * 0.70);
                ctx.lineTo(w * 0.56, h * 0.56);
                ctx.lineTo(w * 0.76, h * 0.38);
                ctx.moveTo(w * 0.41, h * 0.59);
                ctx.lineTo(w * 0.18, h * 0.82);
                ctx.stroke();
                if (iconName === "pin.slash") {
                    ctx.beginPath();
                    ctx.moveTo(w * 0.16, h * 0.18);
                    ctx.lineTo(w * 0.84, h * 0.82);
                    ctx.stroke();
                }
            } else if (iconName === "sliders") {
                // SF slider.horizontal.3
                const ys = [h * 0.26, h * 0.50, h * 0.74];
                const knobs = [w * 0.34, w * 0.66, w * 0.42];
                for (let i = 0; i < 3; i++) {
                    ctx.beginPath();
                    ctx.moveTo(w * 0.14, ys[i]);
                    ctx.lineTo(w * 0.86, ys[i]);
                    ctx.stroke();
                    ctx.beginPath();
                    ctx.arc(knobs[i], ys[i], w * 0.095, 0, Math.PI * 2);
                    ctx.fill();
                }
            } else if (iconName === "folder") {
                ctx.beginPath();
                ctx.moveTo(w * 0.14, h * 0.28);
                ctx.lineTo(w * 0.40, h * 0.28);
                ctx.lineTo(w * 0.48, h * 0.38);
                ctx.lineTo(w * 0.86, h * 0.38);
                ctx.lineTo(w * 0.86, h * 0.78);
                ctx.lineTo(w * 0.14, h * 0.78);
                ctx.closePath();
                ctx.stroke();
            } else if (iconName === "trash") {
                ctx.beginPath();
                ctx.moveTo(w * 0.18, h * 0.28);
                ctx.lineTo(w * 0.82, h * 0.28);
                ctx.moveTo(w * 0.38, h * 0.28);
                ctx.lineTo(w * 0.42, h * 0.17);
                ctx.lineTo(w * 0.58, h * 0.17);
                ctx.lineTo(w * 0.62, h * 0.28);
                ctx.moveTo(w * 0.26, h * 0.28);
                ctx.lineTo(w * 0.30, h * 0.82);
                ctx.lineTo(w * 0.70, h * 0.82);
                ctx.lineTo(w * 0.74, h * 0.28);
                ctx.moveTo(w * 0.44, h * 0.42);
                ctx.lineTo(w * 0.44, h * 0.68);
                ctx.moveTo(w * 0.56, h * 0.42);
                ctx.lineTo(w * 0.56, h * 0.68);
                ctx.stroke();
            } else if (iconName === "sparkles") {
                ctx.beginPath();
                ctx.moveTo(cx, h * 0.14);
                ctx.quadraticCurveTo(cx, cy, w * 0.86, cy);
                ctx.quadraticCurveTo(cx, cy, cx, h * 0.86);
                ctx.quadraticCurveTo(cx, cy, w * 0.14, cy);
                ctx.quadraticCurveTo(cx, cy, cx, h * 0.14);
                ctx.stroke();
            }
        }
    }
}
