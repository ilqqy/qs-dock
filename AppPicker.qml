import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

Item {
    id: picker

    signal closeRequested()

    property string searchQuery: ""
    property string selectedCategory: "all"

    readonly property var categoryDefs: [
        { id: "all", label: "Все", match: [] },
        { id: "network", label: "Интернет", match: ["Network", "WebBrowser", "Email", "InstantMessaging", "Chat"] },
        { id: "dev", label: "Разработка", match: ["Development", "IDE", "TextEditor"] },
        { id: "media", label: "Мультимедиа", match: ["AudioVideo", "Audio", "Video", "Graphics", "Photography"] },
        { id: "games", label: "Игры", match: ["Game"] },
        { id: "office", label: "Офис", match: ["Office", "Education", "Science"] },
        { id: "system", label: "Система", match: ["System", "Settings", "HardwareSettings"] },
        { id: "utility", label: "Утилиты", match: ["Utility", "Accessories", "FileManager"] }
    ]

    function matchesCategory(app, catId) {
        if (catId === "all") return true;
        const cats = app.categories || [];
        let targets = [];
        for (let i = 0; i < categoryDefs.length; i++) {
            if (categoryDefs[i].id === catId) {
                targets = categoryDefs[i].match;
                break;
            }
        }
        for (let i = 0; i < cats.length; i++) {
            if (targets.indexOf(cats[i]) >= 0)
                return true;
        }
        return false;
    }

    // Scored fuzzy subsequence matcher: exact/prefix > substring > fuzzy subsequence
    function matchScore(value, query) {
        const text = String(value || "").toLowerCase();
        if (!text) return -1;
        const idx = text.indexOf(query);
        if (idx >= 0) {
            return (idx === 0 ? 1200 : 1000) - idx * 4 - text.length;
        }
        let qi = 0;
        let prev = -2;
        let score = 0;
        for (let i = 0; i < text.length && qi < query.length; i++) {
            if (text[i] !== query[qi]) continue;
            score += (i === prev + 1) ? 10 : 3;
            if (i === 0 || text[i - 1] === " " || text[i - 1] === "-" || text[i - 1] === ".")
                score += 5;
            prev = i;
            qi++;
        }
        return qi === query.length ? (score - text.length) : -1;
    }

    readonly property var filteredApps: {
        const all = AppService.allDesktopApps || [];
        const q = searchQuery.trim().toLowerCase();
        const cat = selectedCategory;
        const scored = [];

        for (let i = 0; i < all.length; i++) {
            const a = all[i];
            if (!matchesCategory(a, cat))
                continue;
            if (q.length > 0) {
                const s = Math.max(
                    matchScore(a.name, q),
                    matchScore(a.id, q) - 10,
                    matchScore(a.genericName, q) - 25,
                    matchScore(a.comment, q) - 40,
                    a.keywords ? (matchScore(a.keywords.join(" "), q) - 30) : -1
                );
                if (s < 0)
                    continue;
                scored.push({ app: a, score: s });
            } else {
                scored.push({ app: a, score: 0 });
            }
        }

        if (q.length > 0) {
            scored.sort((x, y) => (y.score - x.score) || x.app.name.localeCompare(y.app.name));
        }
        return scored.map(item => item.app);
    }

    function toggleCurrentSelection() {
        const idx = appListView.currentIndex;
        if (idx < 0 || idx >= filteredApps.length) return;
        const app = filteredApps[idx];
        if (ConfigService.isPinned(app.id))
            ConfigService.unpinById(app.id);
        else
            ConfigService.pinDesktopApp(app.id);
    }

    onFilteredAppsChanged: {
        appListView.currentIndex = filteredApps.length > 0 ? 0 : -1;
    }

    onVisibleChanged: {
        if (visible) {
            Qt.callLater(() => searchInput.forceActiveFocus());
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        // Header bar
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                text: "Установленные приложения"
                textFormat: Text.PlainText
                color: ThemeService.textPrimary
                font.family: ThemeService.fontFamily
                font.pixelSize: 16
                font.weight: Font.DemiBold
            }

            Rectangle {
                radius: 8
                color: ThemeService.controlBg
                implicitWidth: countBadge.implicitWidth + 12
                implicitHeight: 22

                Text {
                    id: countBadge
                    anchors.centerIn: parent
                    text: picker.filteredApps.length + " из " + AppService.allDesktopApps.length
                    textFormat: Text.PlainText
                    color: ThemeService.textSecondary
                    font.family: ThemeService.fontFamily
                    font.pixelSize: 11
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                implicitWidth: backTxt.implicitWidth + 22
                implicitHeight: 30
                radius: 8
                color: backMouse.containsMouse ? ThemeService.controlHover : ThemeService.controlBg
                border.width: 1
                border.color: ThemeService.settingsCardBorder

                Text {
                    id: backTxt
                    anchors.centerIn: parent
                    text: "← Назад к закреплённым"
                    textFormat: Text.PlainText
                    color: ThemeService.textPrimary
                    font.family: ThemeService.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: backMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: picker.closeRequested()
                }
            }
        }

        // Search input box
        Rectangle {
            Layout.fillWidth: true
            height: 38
            radius: 10
            color: ThemeService.settingsCardBg
            border.width: 1
            border.color: searchInput.activeFocus ? ThemeService.accent : ThemeService.settingsCardBorder

            Behavior on border.color { ColorAnimation { duration: ConfigService.duration(140); easing.type: Easing.OutCubic } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 10
                spacing: 8

                Text {
                    text: "⌕"
                    textFormat: Text.PlainText
                    color: ThemeService.textMuted
                    font.family: ThemeService.fontFamily
                    font.pixelSize: 16
                }

                TextInput {
                    id: searchInput
                    Layout.fillWidth: true
                    text: picker.searchQuery
                    onTextChanged: picker.searchQuery = text
                    color: ThemeService.textPrimary
                    selectionColor: ThemeService.accent
                    selectedTextColor: ThemeService.accentText
                    font.family: ThemeService.fontFamily
                    font.pixelSize: 13
                    clip: true
                    verticalAlignment: TextInput.AlignVCenter

                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Down) {
                            appListView.currentIndex = Math.min(appListView.count - 1, appListView.currentIndex + 1);
                            appListView.positionViewAtIndex(appListView.currentIndex, ListView.Contain);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Up) {
                            appListView.currentIndex = Math.max(0, appListView.currentIndex - 1);
                            appListView.positionViewAtIndex(appListView.currentIndex, ListView.Contain);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            picker.toggleCurrentSelection();
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Escape) {
                            picker.closeRequested();
                            event.accepted = true;
                        }
                    }

                    Text {
                        visible: searchInput.text.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Поиск по названию, описанию или ID (Nix, Flatpak, XDG)…"
                        textFormat: Text.PlainText
                        color: ThemeService.textMuted
                        font.family: ThemeService.fontFamily
                        font.pixelSize: 13
                    }
                }

                Rectangle {
                    visible: picker.searchQuery.length > 0
                    width: 20
                    height: 20
                    radius: 10
                    color: clearMouse.containsMouse ? ThemeService.controlHover : ThemeService.controlBg

                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        textFormat: Text.PlainText
                        color: ThemeService.textSecondary
                        font.pixelSize: 13
                    }

                    MouseArea {
                        id: clearMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            picker.searchQuery = "";
                            searchInput.forceActiveFocus();
                        }
                    }
                }
            }
        }

        // Category chips
        Flickable {
            Layout.fillWidth: true
            height: 30
            contentWidth: catRow.implicitWidth
            contentHeight: 30
            clip: true
            flickableDirection: Flickable.HorizontalFlick

            Row {
                id: catRow
                spacing: 6

                Repeater {
                    model: picker.categoryDefs

                    Rectangle {
                        required property var modelData
                        readonly property bool selected: picker.selectedCategory === modelData.id
                        width: catLbl.implicitWidth + 18
                        height: 28
                        radius: 8
                        color: selected
                            ? ThemeService.accent
                            : (catMouse.containsMouse ? ThemeService.controlHover : ThemeService.controlBg)

                        Behavior on color { ColorAnimation { duration: ConfigService.duration(130); easing.type: Easing.OutCubic } }

                        Text {
                            id: catLbl
                            anchors.centerIn: parent
                            text: modelData.label
                            textFormat: Text.PlainText
                            color: selected ? ThemeService.accentText : ThemeService.textSecondary
                            font.family: ThemeService.fontFamily
                            font.pixelSize: 12
                            font.weight: selected ? Font.DemiBold : Font.Normal
                        }

                        MouseArea {
                            id: catMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: picker.selectedCategory = modelData.id
                        }
                    }
                }
            }
        }

        // Virtualized list of installed apps
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 12
            color: ThemeService.settingsCardBg
            border.width: 1
            border.color: ThemeService.settingsCardBorder
            clip: true

            ListView {
                id: appListView
                anchors.fill: parent
                anchors.margins: 6
                spacing: 4
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: picker.filteredApps

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                }

                delegate: Rectangle {
                    id: appRow
                    required property var modelData
                    required property int index
                    readonly property bool pinned: {
                        // Reactively re-evaluate when ConfigService.pinnedApps changes
                        const _deps = ConfigService.pinnedApps;
                        return ConfigService.isPinned(modelData.id);
                    }

                    width: appListView.width - 6
                    height: 54
                    radius: 10
                    color: (rowHover.containsMouse || appListView.currentIndex === index)
                        ? ThemeService.controlBg
                        : "transparent"

                    Behavior on color { ColorAnimation { duration: ConfigService.duration(100); easing.type: Easing.OutCubic } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 12

                        // App icon (original colors)
                        Item {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36

                            readonly property string src: AppService.iconSourceFor(appRow.modelData.icon)

                            Image {
                                id: appImg
                                anchors.fill: parent
                                source: parent.src
                                sourceSize: Qt.size(72, 72)
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                mipmap: true
                                asynchronous: true
                                visible: source !== "" && status !== Image.Error
                            }

                            Rectangle {
                                visible: !appImg.visible
                                anchors.fill: parent
                                radius: 9
                                color: ThemeService.fallbackTileBg
                                border.width: 1
                                border.color: ThemeService.settingsCardBorder

                                Text {
                                    anchors.centerIn: parent
                                    text: (appRow.modelData.name.charAt(0) || "?").toUpperCase()
                                    textFormat: Text.PlainText
                                    color: ThemeService.textPrimary
                                    font.family: ThemeService.fontFamily
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                }
                            }
                        }

                        // Name & description
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    Layout.maximumWidth: 260
                                    text: appRow.modelData.name
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    color: ThemeService.textPrimary
                                    font.family: ThemeService.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                }

                                Rectangle {
                                    radius: 5
                                    color: ThemeService.controlBg
                                    implicitWidth: srcTxt.implicitWidth + 8
                                    implicitHeight: 16

                                    Text {
                                        id: srcTxt
                                        anchors.centerIn: parent
                                        text: appRow.modelData.source
                                        textFormat: Text.PlainText
                                        color: ThemeService.textMuted
                                        font.family: ThemeService.fontFamily
                                        font.pixelSize: 10
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: appRow.modelData.comment || appRow.modelData.genericName || appRow.modelData.id
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: ThemeService.textSecondary
                                font.family: ThemeService.fontFamily
                                font.pixelSize: 11
                            }
                        }

                        // Pin / Unpin toggle button
                        Rectangle {
                            implicitWidth: pinBtnTxt.implicitWidth + 20
                            implicitHeight: 30
                            radius: 8
                            color: appRow.pinned
                                ? (pinBtnMouse.containsMouse ? ThemeService.dangerSoft : ThemeService.accentSoft)
                                : (pinBtnMouse.containsMouse ? ThemeService.accent : ThemeService.controlBg)

                            Behavior on color { ColorAnimation { duration: ConfigService.duration(120); easing.type: Easing.OutCubic } }

                            Text {
                                id: pinBtnTxt
                                anchors.centerIn: parent
                                text: appRow.pinned
                                    ? (pinBtnMouse.containsMouse ? "Удалить" : "✓ В Dock")
                                    : "+ Добавить"
                                textFormat: Text.PlainText
                                color: appRow.pinned
                                    ? (pinBtnMouse.containsMouse ? ThemeService.danger : ThemeService.accent)
                                    : (pinBtnMouse.containsMouse ? ThemeService.accentText : ThemeService.textPrimary)
                                font.family: ThemeService.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            MouseArea {
                                id: pinBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (appRow.pinned)
                                        ConfigService.unpinById(appRow.modelData.id);
                                    else
                                        ConfigService.pinDesktopApp(appRow.modelData.id);
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: rowHover
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                    }
                }
            }

            // Empty search state
            Text {
                visible: picker.filteredApps.length === 0
                anchors.centerIn: parent
                text: "Приложения не найдены"
                textFormat: Text.PlainText
                color: ThemeService.textMuted
                font.family: ThemeService.fontFamily
                font.pixelSize: 14
            }
        }
    }
}
