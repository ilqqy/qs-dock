import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: popup

    property var dockWindow: null
    property int menuLeftMargin: 0
    property int menuBottomMargin: 96
    readonly property bool isOpen: visible
    property bool draggingFile: false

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
        const rawLeft = Math.round(dockScreenX + centerInDock - popup.implicitWidth / 2);
        popup.menuLeftMargin = Math.max(12, Math.min(scrW - popup.implicitWidth - 12, rawLeft));
        popup.menuBottomMargin = dockWindow.restPillHeight + ConfigService.bottomMargin + 14;
    }

    function toggleFor(targetItem) {
        if (visible) {
            visible = false;
            return;
        }
        AppService.refreshDownloads();
        computePosition(targetItem);
        visible = true;
    }

    function close() {
        visible = false;
    }

    screen: dockWindow ? dockWindow.targetScreen : null
    visible: false
    color: "transparent"

    // Shares qs-dock-menu namespace -> automatically gets Hyprland frosted blur!
    WlrLayershell.namespace: dockWindow && dockWindow.blurEnabled ? "qs-dock-menu" : "qs-dock-menu-plain"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: popup.visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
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

    readonly property int rowHeight: 52
    readonly property int listDesiredHeight: AppService.downloadsList.length === 0
        ? 88 : Math.min(6, AppService.downloadsList.length) * rowHeight

    implicitWidth: 324
    implicitHeight: 54 + 1 + listDesiredHeight + 1 + 42

    HyprlandFocusGrab {
        windows: [popup]
        active: popup.visible && !popup.draggingFile
        onCleared: if (!popup.draggingFile) popup.close()
    }

    // Keep the Wayland source surface alive while allowing drops through it.
    mask: Region { item: popup.draggingFile ? null : card }
    Item {
        id: fileDrag
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction
        Drag.proposedAction: Qt.CopyAction
        Drag.imageSourceSize: Qt.size(40, 40)
        Drag.hotSpot: Qt.point(16, 16)
        Drag.onDragFinished: {
            popup.close();
            popup.draggingFile = false;
        }
    }

    // Unified iOS Liquid Glass palette harmonized with Pywal
    readonly property color iosSurface: ThemeService.isLightPalette
        ? ThemeService.withAlpha(ThemeService.mix(ThemeService.rawBg, Qt.color("#ffffff"), 0.55), 0.88)
        : ThemeService.withAlpha(ThemeService.mix(ThemeService.rawBg, Qt.color("#1c1c1e"), 0.58), 0.86)

    readonly property color iosSeparator: ThemeService.isLightPalette
        ? Qt.rgba(0, 0, 0, 0.09)
        : Qt.rgba(1, 1, 1, 0.10)

    readonly property color iosRowHover: ThemeService.isLightPalette
        ? Qt.rgba(0, 0, 0, 0.07)
        : Qt.rgba(1, 1, 1, 0.11)

    readonly property color iosBorderOuter: ThemeService.isLightPalette
        ? Qt.rgba(0, 0, 0, 0.10)
        : Qt.rgba(1, 1, 1, 0.16)

    Rectangle {
        id: card
        visible: !popup.draggingFile
        anchors.fill: parent
        radius: 16
        color: popup.iosSurface
        border.width: 1
        border.color: popup.iosBorderOuter
        clip: true

        // Top subtle glass specular rim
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

        // Authentic iOS spring pop animation
        scale: popup.visible ? 1.0 : 0.88
        opacity: popup.visible ? 1.0 : 0.0
        transformOrigin: Item.Bottom

        Behavior on scale {
            NumberAnimation {
                duration: ConfigService.duration(210)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.22, 1.12, 0.36, 1.0, 1.0, 1.0]
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: ConfigService.duration(130)
                easing.type: Easing.OutCubic
            }
        }

        Item {
            focus: popup.visible
            Keys.onEscapePressed: popup.close()
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Header
            Item {
                Layout.fillWidth: true
                implicitHeight: 54

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 14
                    spacing: 10

                    Image {
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        source: AppService.iconSourceFor("folder-download")
                        sourceSize: Qt.size(64, 64)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            text: "Загрузки"
                            textFormat: Text.PlainText
                            color: ThemeService.textPrimary
                            font.family: ThemeService.fontFamily
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                        }

                        Text {
                            text: AppService.downloadsTotalCount === 0
                                ? "Папка пуста"
                                : (AppService.downloadsTotalCount + " файлов в ~/Downloads")
                            textFormat: Text.PlainText
                            color: ThemeService.textMuted
                            font.family: ThemeService.fontFamily
                            font.pixelSize: 11
                        }
                    }

                    // Refresh icon button
                    Rectangle {
                        width: 28
                        height: 28
                        radius: 14
                        color: refMouse.containsMouse ? popup.iosRowHover : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: "↻"
                            textFormat: Text.PlainText
                            color: ThemeService.textSecondary
                            font.pixelSize: 14
                        }

                        MouseArea {
                            id: refMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            preventStealing: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: AppService.refreshDownloads()
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: popup.iosSeparator
            }

            // Recent files list
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: filesList
                    anchors.fill: parent
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: AppService.downloadsList

                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                    }

                    delegate: Rectangle {
                        id: fileRow
                        required property var modelData
                        required property int index

                        width: filesList.width
                        height: popup.rowHeight
                        color: fileMouse.containsMouse ? popup.iosRowHover : "transparent"

                        Behavior on color { ColorAnimation { duration: 80 } }

                        Rectangle {
                            visible: fileRow.index > 0
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 60
                            height: 1
                            color: popup.iosSeparator
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 12

                            // Thumbnail (live preview for images, system icon for others)
                            Rectangle {
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                radius: 8
                                color: fileRow.modelData.isImage ? Qt.rgba(0, 0, 0, 0.25) : "transparent"
                                clip: true

                                Image {
                                    id: thumbnail
                                    anchors.fill: parent
                                    source: fileRow.modelData.isImage
                                        ? fileRow.modelData.fileUrl
                                        : AppService.iconSourceFor(fileRow.modelData.iconName)
                                    sourceSize: Qt.size(72, 72)
                                    fillMode: fileRow.modelData.isImage
                                        ? Image.PreserveAspectCrop
                                        : Image.PreserveAspectFit
                                    smooth: true
                                    mipmap: true
                                    asynchronous: true
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    Layout.fillWidth: true
                                    text: fileRow.modelData.name
                                    textFormat: Text.PlainText
                                    elide: Text.ElideMiddle
                                    color: ThemeService.textPrimary
                                    font.family: ThemeService.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.Normal
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: fileRow.modelData.sizeText + "  ·  " + fileRow.modelData.dateText
                                    textFormat: Text.PlainText
                                    color: ThemeService.textMuted
                                    font.family: ThemeService.fontFamily
                                    font.pixelSize: 11
                                }
                            }
                        }

                        MouseArea {
                            id: fileMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            preventStealing: true
                            cursorShape: Qt.PointingHandCursor
                            property point origin
                            property bool dragged: false
                            onPressed: mouse => {
                                origin = Qt.point(mouse.x, mouse.y);
                                dragged = false;
                            }
                            onPositionChanged: mouse => {
                                if (!pressed || dragged || Math.hypot(mouse.x - origin.x, mouse.y - origin.y)
                                        < Qt.styleHints.startDragDistance) return;
                                dragged = true;
                                fileDrag.Drag.mimeData = { "text/uri-list": [fileRow.modelData.fileUrl] };
                                fileDrag.Drag.imageSource = thumbnail.source;
                                popup.draggingFile = true;
                                fileDrag.Drag.active = true;
                            }
                            onClicked: {
                                if (dragged) return;
                                AppService.openFile(fileRow.modelData.path);
                                popup.close();
                            }
                        }
                    }
                }

                Text {
                    visible: AppService.downloadsList.length === 0
                    anchors.centerIn: parent
                    text: "В папке «Загрузки» пока пусто"
                    textFormat: Text.PlainText
                    color: ThemeService.textMuted
                    font.family: ThemeService.fontFamily
                    font.pixelSize: 13
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: popup.iosSeparator
            }

            // Footer: Open in Files (macOS "Open in Finder" style)
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 42
                bottomLeftRadius: card.radius
                bottomRightRadius: card.radius
                color: openDirMouse.containsMouse ? popup.iosRowHover : "transparent"

                Behavior on color { ColorAnimation { duration: 80 } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16

                    Text {
                        Layout.fillWidth: true
                        text: "Открыть в Файлах"
                        textFormat: Text.PlainText
                        color: ThemeService.accent
                        font.family: ThemeService.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                    }

                    Text {
                        text: "↗"
                        textFormat: Text.PlainText
                        color: ThemeService.accent
                        font.family: ThemeService.fontFamily
                        font.pixelSize: 14
                    }
                }

                MouseArea {
                    id: openDirMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        AppService.openDownloadsFolder();
                        popup.close();
                    }
                }
            }
        }
    }
}
