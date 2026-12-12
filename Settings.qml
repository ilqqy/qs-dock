import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell

FloatingWindow {
    id: win

    signal closedByUser()

    title: "QS Dock — Настройки"
    implicitWidth: 860
    implicitHeight: 650
    minimumSize: Qt.size(720, 520)
    color: "transparent"

    onClosed: closedByUser()

    property int currentTab: 0
    property bool showingAppPicker: ConfigService.settingsStartInPicker
    property bool showingCustomForm: false
    property string editingCustomId: ""

    Connections {
        target: ConfigService
        function onSettingsStartInPickerChanged() {
            if (ConfigService.settingsStartInPicker) {
                win.currentTab = 0;
                win.showingCustomForm = false;
                win.showingAppPicker = true;
            }
        }
    }

    // Custom app form state
    property string formName: ""
    property string formExec: ""
    property string formIcon: ""
    property string formWmClass: ""

    // Curated custom color presets
    readonly property var colorPresets: [
        { name: "macOS Dark", bg: "#161821", fg: "#eef1f8", accent: "#0a84ff", border: "#ffffff", danger: "#ff453a" },
        { name: "macOS Light", bg: "#f2f4f8", fg: "#181a20", accent: "#007aff", border: "#181a20", danger: "#ff3b30" },
        { name: "Catppuccin", bg: "#1e1e2e", fg: "#cdd6f4", accent: "#cba6f7", border: "#cdd6f4", danger: "#f38ba8" },
        { name: "Tokyo Night", bg: "#1a1b26", fg: "#c0caf5", accent: "#7aa2f7", border: "#a9b1d6", danger: "#f7768e" },
        { name: "Nord", bg: "#2e3440", fg: "#eceff4", accent: "#88c0d0", border: "#d8dee9", danger: "#bf616a" },
        { name: "Rosé Pine", bg: "#191724", fg: "#e0def4", accent: "#ebbcba", border: "#e0def4", danger: "#eb6f92" }
    ]

    function openNewCustomForm() {
        editingCustomId = "";
        formName = "";
        formExec = "";
        formIcon = "";
        formWmClass = "";
        showingAppPicker = false;
        showingCustomForm = true;
    }

    function openEditCustomForm(entry) {
        editingCustomId = entry.id;
        formName = entry.name || "";
        formExec = entry.exec || "";
        formIcon = entry.icon || "";
        formWmClass = entry.wmClass || "";
        showingAppPicker = false;
        showingCustomForm = true;
    }

    function submitCustomForm() {
        if (formExec.trim().length === 0)
            return;
        if (editingCustomId.length > 0) {
            ConfigService.updateCustomApp(editingCustomId, formName, formExec, formIcon, formWmClass);
        } else {
            ConfigService.addCustomApp(formName, formExec, formIcon, formWmClass);
        }
        showingCustomForm = false;
        editingCustomId = "";
    }

    Rectangle {
        anchors.fill: parent
        radius: 14
        color: ThemeService.settingsBg
        border.width: 1
        border.color: ThemeService.settingsCardBorder
        clip: true

        // Escape closes Settings
        Item {
            focus: true
            Keys.onEscapePressed: {
                if (win.showingAppPicker) {
                    win.showingAppPicker = false;
                } else if (win.showingCustomForm) {
                    win.showingCustomForm = false;
                } else {
                    win.closedByUser();
                }
            }
        }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // =================================================================
            // Left Frosted Sidebar Navigation
            // =================================================================
            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 215
                color: ThemeService.settingsSidebarBg

                // Right vertical hairline divider
                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    width: 1
                    color: ThemeService.settingsCardBorder
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 6

                    // Draggable title/brand header
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 54

                        MouseArea {
                            anchors.fill: parent
                            onPressed: win.startSystemMove()
                        }

                        RowLayout {
                            anchors.fill: parent
                            spacing: 10

                            Rectangle {
                                width: 34
                                height: 34
                                radius: 9
                                color: ThemeService.accentSoft
                                border.width: 1
                                border.color: ThemeService.accent

                                Text {
                                    anchors.centerIn: parent
                                    text: "◈"
                                    textFormat: Text.PlainText
                                    color: ThemeService.accent
                                    font.pixelSize: 17
                                }
                            }

                            ColumnLayout {
                                spacing: 1
                                Text {
                                    text: "QS Dock"
                                    textFormat: Text.PlainText
                                    color: ThemeService.textPrimary
                                    font.family: ThemeService.fontFamily
                                    font.pixelSize: 15
                                    font.weight: Font.Bold
                                }
                                Text {
                                    text: "Quickshell · Hyprland"
                                    textFormat: Text.PlainText
                                    color: ThemeService.textMuted
                                    font.family: ThemeService.fontFamily
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.bottomMargin: 6
                        height: 1
                        color: ThemeService.settingsCardBorder
                    }

                    // Sidebar tabs
                    SidebarItem {
                        iconGlyph: "⊞"
                        label: "Приложения"
                        active: win.currentTab === 0
                        onClicked: {
                            win.currentTab = 0;
                            win.showingAppPicker = false;
                            win.showingCustomForm = false;
                        }
                    }

                    SidebarItem {
                        iconGlyph: "◐"
                        label: "Внешний вид"
                        active: win.currentTab === 1
                        onClicked: win.currentTab = 1
                    }

                    SidebarItem {
                        iconGlyph: "⇄"
                        label: "Поведение"
                        active: win.currentTab === 2
                        onClicked: win.currentTab = 2
                    }

                    Item { Layout.fillHeight: true }

                    // Live status card at sidebar bottom
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: statusCol.implicitHeight + 18
                        radius: 10
                        color: ThemeService.settingsCardBg
                        border.width: 1
                        border.color: ThemeService.settingsCardBorder

                        ColumnLayout {
                            id: statusCol
                            anchors.fill: parent
                            anchors.margins: 9
                            spacing: 4

                            RowLayout {
                                spacing: 6
                                Rectangle {
                                    width: 7
                                    height: 7
                                    radius: 3.5
                                    color: ThemeService.usePywal ? ThemeService.accent : ThemeService.textSecondary
                                }
                                Text {
                                    text: ThemeService.usePywal ? "Палитра: Pywal" : "Палитра: своя"
                                    textFormat: Text.PlainText
                                    color: ThemeService.textPrimary
                                    font.family: ThemeService.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "Автосохранение активно"
                                textFormat: Text.PlainText
                                color: ThemeService.textMuted
                                font.family: ThemeService.fontFamily
                                font.pixelSize: 10
                            }
                        }
                    }

                    // Close button
                    Rectangle {
                        Layout.fillWidth: true
                        height: 32
                        radius: 8
                        color: closeWinMouse.containsMouse ? ThemeService.controlHover : ThemeService.controlBg
                        border.width: 1
                        border.color: ThemeService.settingsCardBorder

                        Text {
                            anchors.centerIn: parent
                            text: "Закрыть"
                            textFormat: Text.PlainText
                            color: ThemeService.textPrimary
                            font.family: ThemeService.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }

                        MouseArea {
                            id: closeWinMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.closedByUser()
                        }
                    }
                }
            }

            // =================================================================
            // Right Content Pane
            // =================================================================
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // Top drag handle bar for easy window movement
                MouseArea {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 22
                    onPressed: win.startSystemMove()
                }

                // -------------------------------------------------------------
                // TAB 0: ПРИЛОЖЕНИЯ
                // -------------------------------------------------------------
                Item {
                    visible: win.currentTab === 0
                    anchors.fill: parent
                    anchors.margins: 22

                    // Sub-view A: AppPicker
                    AppPicker {
                        visible: win.showingAppPicker
                        anchors.fill: parent
                        onCloseRequested: win.showingAppPicker = false
                    }

                    // Sub-view B: Pinned apps & visibility settings
                    ScrollView {
                        visible: !win.showingAppPicker
                        anchors.fill: parent
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width
                            spacing: 16

                            PageHeader {
                                title: "Приложения"
                                subtitle: "Управление закреплёнными иконками, порядком и отображением запущенных окон"
                            }

                            // Display mode card
                            SettingsCard {
                                title: "Отображение"

                                ToggleRow {
                                    label: "Показывать только выбранные приложения"
                                    description: "Скрывать все незакреплённые запущенные программы"
                                    checked: ConfigService.showOnlyPinned
                                    onToggled: v => ConfigService.showOnlyPinned = v
                                }

                                CardDivider {}

                                ToggleRow {
                                    label: "Показывать незакреплённые запущенные приложения"
                                    description: "Автоматически добавлять открытые программы в правую часть Dock"
                                    checked: ConfigService.showRunningUnpinned
                                    onToggled: v => ConfigService.showRunningUnpinned = v
                                }

                                CardDivider {}

                                ToggleRow {
                                    label: "Разделитель между закреплёнными и запущенными"
                                    description: "Тонкая вертикальная линия в стиле macOS"
                                    checked: ConfigService.showSeparator
                                    onToggled: v => ConfigService.showSeparator = v
                                }

                                CardDivider {}

                                ToggleRow {
                                    label: "Папка «Загрузки» (стек последних файлов)"
                                    description: "Быстрый просмотр и открытие свежих файлов из ~/Downloads"
                                    checked: ConfigService.showDownloads
                                    onToggled: v => ConfigService.showDownloads = v
                                }

                                CardDivider {}

                                ToggleRow {
                                    label: "Корзина справа в Dock"
                                    description: "Отображает наполненность и позволяет очищать корзину по ПКМ"
                                    checked: ConfigService.showTrash
                                    onToggled: v => ConfigService.showTrash = v
                                }
                            }

                            // Action bar for pinned apps
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Text {
                                    text: "Закреплённые приложения (" + ConfigService.pinnedApps.length + ")"
                                    textFormat: Text.PlainText
                                    color: ThemeService.textPrimary
                                    font.family: ThemeService.fontFamily
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }

                                Item { Layout.fillWidth: true }

                                ActionButton {
                                    label: "+ Своя команда"
                                    primary: false
                                    onClicked: win.openNewCustomForm()
                                }

                                ActionButton {
                                    label: "+ Добавить приложение"
                                    primary: true
                                    onClicked: {
                                        win.showingCustomForm = false;
                                        win.showingAppPicker = true;
                                    }
                                }
                            }

                            // Inline Custom Command Editor Form
                            SettingsCard {
                                visible: win.showingCustomForm
                                title: win.editingCustomId.length > 0 ? "Редактировать команду" : "Новая команда запуска"

                                FormField {
                                    label: "Название"
                                    placeholder: "Например: Neovim"
                                    value: win.formName
                                    onEdited: v => win.formName = v
                                }

                                FormField {
                                    label: "Команда запуска *"
                                    placeholder: "Например: kitty -e nvim"
                                    value: win.formExec
                                    onEdited: v => win.formExec = v
                                }

                                FormField {
                                    label: "Иконка (имя из темы или путь к файлу)"
                                    placeholder: "Например: nvim или /path/to/icon.png"
                                    value: win.formIcon
                                    onEdited: v => win.formIcon = v
                                }

                                FormField {
                                    label: "Класс окна Hyprland (опционально)"
                                    placeholder: "Например: kitty или com.example.app"
                                    value: win.formWmClass
                                    onEdited: v => win.formWmClass = v
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Item { Layout.fillWidth: true }

                                    ActionButton {
                                        label: "Отмена"
                                        primary: false
                                        onClicked: win.showingCustomForm = false
                                    }

                                    ActionButton {
                                        label: win.editingCustomId.length > 0 ? "Сохранить" : "Добавить в Dock"
                                        primary: true
                                        onClicked: win.submitCustomForm()
                                    }
                                }
                            }

                            // Pinned list card
                            SettingsCard {
                                title: ""

                                Text {
                                    visible: ConfigService.pinnedApps.length === 0
                                    Layout.fillWidth: true
                                    Layout.topMargin: 8
                                    Layout.bottomMargin: 8
                                    horizontalAlignment: Text.AlignHCenter
                                    text: "Нет закреплённых приложений. Нажмите «+ Добавить приложение» выше."
                                    textFormat: Text.PlainText
                                    color: ThemeService.textMuted
                                    font.family: ThemeService.fontFamily
                                    font.pixelSize: 12
                                }

                                Repeater {
                                    model: ConfigService.pinnedApps

                                    ColumnLayout {
                                        id: pinDelegate
                                        required property int index
                                        required property var modelData

                                        readonly property var desktopEntry: modelData.type === "desktop"
                                            ? AppService.findDesktopEntry(modelData.id)
                                            : null
                                        readonly property string displayName: modelData.type === "custom"
                                            ? (modelData.name || modelData.exec)
                                            : (desktopEntry ? desktopEntry.name : modelData.id)
                                        readonly property string displayIcon: modelData.type === "custom"
                                            ? (modelData.icon || "")
                                            : (desktopEntry ? desktopEntry.icon : "")
                                        readonly property string displaySub: modelData.type === "custom"
                                            ? ("Команда: " + modelData.exec)
                                            : (modelData.id)

                                        Layout.fillWidth: true
                                        spacing: 0

                                        CardDivider { visible: pinDelegate.index > 0 }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Layout.topMargin: 6
                                            Layout.bottomMargin: 6
                                            spacing: 10

                                            // App icon
                                            Item {
                                                Layout.preferredWidth: 32
                                                Layout.preferredHeight: 32

                                                readonly property string src: AppService.iconSourceFor(pinDelegate.displayIcon)

                                                Image {
                                                    id: pImg
                                                    anchors.fill: parent
                                                    source: parent.src
                                                    sourceSize: Qt.size(64, 64)
                                                    fillMode: Image.PreserveAspectFit
                                                    smooth: true
                                                    mipmap: true
                                                    visible: source !== "" && status !== Image.Error
                                                }

                                                Rectangle {
                                                    visible: !pImg.visible
                                                    anchors.fill: parent
                                                    radius: 8
                                                    color: ThemeService.fallbackTileBg
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: (pinDelegate.displayName.charAt(0) || "?").toUpperCase()
                                                        textFormat: Text.PlainText
                                                        color: ThemeService.textPrimary
                                                        font.family: ThemeService.fontFamily
                                                        font.pixelSize: 13
                                                        font.weight: Font.DemiBold
                                                    }
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1

                                                RowLayout {
                                                    spacing: 6
                                                    Text {
                                                        text: pinDelegate.displayName
                                                        textFormat: Text.PlainText
                                                        elide: Text.ElideRight
                                                        color: ThemeService.textPrimary
                                                        font.family: ThemeService.fontFamily
                                                        font.pixelSize: 13
                                                        font.weight: Font.Medium
                                                    }
                                                    Rectangle {
                                                        visible: pinDelegate.modelData.type === "custom"
                                                        radius: 5
                                                        color: ThemeService.accentSoft
                                                        implicitWidth: cBadge.implicitWidth + 8
                                                        implicitHeight: 16
                                                        Text {
                                                            id: cBadge
                                                            anchors.centerIn: parent
                                                            text: "Команда"
                                                            textFormat: Text.PlainText
                                                            color: ThemeService.accent
                                                            font.family: ThemeService.fontFamily
                                                            font.pixelSize: 10
                                                        }
                                                    }
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: pinDelegate.displaySub
                                                    textFormat: Text.PlainText
                                                    elide: Text.ElideRight
                                                    color: ThemeService.textMuted
                                                    font.family: ThemeService.fontFamily
                                                    font.pixelSize: 11
                                                }
                                            }

                                            // Reorder Up
                                            MiniIconButton {
                                                glyph: "↑"
                                                enabled: pinDelegate.index > 0
                                                onClicked: ConfigService.movePinned(pinDelegate.index, pinDelegate.index - 1)
                                            }

                                            // Reorder Down
                                            MiniIconButton {
                                                glyph: "↓"
                                                enabled: pinDelegate.index < ConfigService.pinnedApps.length - 1
                                                onClicked: ConfigService.movePinned(pinDelegate.index, pinDelegate.index + 1)
                                            }

                                            // Edit custom
                                            MiniIconButton {
                                                visible: pinDelegate.modelData.type === "custom"
                                                glyph: "✎"
                                                onClicked: win.openEditCustomForm(pinDelegate.modelData)
                                            }

                                            // Remove
                                            MiniIconButton {
                                                glyph: "✕"
                                                destructive: true
                                                onClicked: ConfigService.removePinnedAt(pinDelegate.index)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // -------------------------------------------------------------
                // TAB 1: ВНЕШНИЙ ВИД
                // -------------------------------------------------------------
                ScrollView {
                    visible: win.currentTab === 1
                    anchors.fill: parent
                    anchors.margins: 22
                    clip: true
                    contentWidth: availableWidth

                    ColumnLayout {
                        width: parent.width
                        spacing: 16

                        PageHeader {
                            title: "Внешний вид"
                            subtitle: "Геометрия, анимация увеличения, стеклянный эффект и цветовая палитра"
                        }

                        // Geometry & surface card
                        SettingsCard {
                            title: "Размеры и поверхность"

                            SliderRow {
                                label: "Размер иконок"
                                valueText: ConfigService.iconSize + " px"
                                from: 28; to: 84; stepSize: 2
                                value: ConfigService.iconSize
                                onMoved: v => ConfigService.iconSize = Math.round(v)
                            }

                            CardDivider {}

                            SliderRow {
                                label: "Расстояние между иконками"
                                valueText: ConfigService.iconSpacing + " px"
                                from: 0; to: 24; stepSize: 1
                                value: ConfigService.iconSpacing
                                onMoved: v => ConfigService.iconSpacing = Math.round(v)
                            }

                            CardDivider {}

                            SliderRow {
                                label: "Прозрачность фона"
                                valueText: Math.round(ConfigService.backgroundOpacity * 100) + "%"
                                from: 0.10; to: 1.00; stepSize: 0.02
                                value: ConfigService.backgroundOpacity
                                onMoved: v => ConfigService.backgroundOpacity = v
                            }

                            CardDivider {}

                            SliderRow {
                                label: "Радиус скругления"
                                valueText: ConfigService.cornerRadius + " px"
                                from: 0; to: 36; stepSize: 1
                                value: ConfigService.cornerRadius
                                onMoved: v => ConfigService.cornerRadius = Math.round(v)
                            }

                            CardDivider {}

                            SliderRow {
                                label: "Толщина рамки"
                                valueText: ConfigService.borderWidth.toFixed(1) + " px"
                                from: 0.0; to: 4.0; stepSize: 0.5
                                value: ConfigService.borderWidth
                                onMoved: v => ConfigService.borderWidth = v
                            }

                            CardDivider {}

                            SliderRow {
                                label: "Отступ от края экрана"
                                valueText: ConfigService.bottomMargin + " px"
                                from: 0; to: 48; stepSize: 1
                                value: ConfigService.bottomMargin
                                onMoved: v => ConfigService.bottomMargin = Math.round(v)
                            }
                        }

                        // Magnification & Animation card
                        SettingsCard {
                            title: "Увеличение и анимации"

                            SliderRow {
                                label: "Степень увеличения иконок"
                                valueText: ConfigService.magnificationScale.toFixed(2) + "×"
                                from: 1.0; to: 2.2; stepSize: 0.05
                                value: ConfigService.magnificationScale
                                onMoved: v => ConfigService.magnificationScale = v
                            }

                            CardDivider {}

                            SliderRow {
                                label: "Радиус эффекта на соседние иконки"
                                valueText: ConfigService.magnificationRadius.toFixed(1)
                                from: 1.0; to: 5.0; stepSize: 0.1
                                value: ConfigService.magnificationRadius
                                onMoved: v => ConfigService.magnificationRadius = v
                            }

                            CardDivider {}

                            SliderRow {
                                label: "Скорость анимаций"
                                valueText: ConfigService.animationSpeed.toFixed(1) + "×"
                                from: 0.3; to: 2.5; stepSize: 0.1
                                value: ConfigService.animationSpeed
                                onMoved: v => ConfigService.animationSpeed = v
                            }

                            CardDivider {}

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    text: "Кривая плавности (Easing)"
                                    textFormat: Text.PlainText
                                    color: ThemeService.textPrimary
                                    font.family: ThemeService.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                }

                                SegmentedControl {
                                    options: [
                                        { id: "smooth", label: "Плавная" },
                                        { id: "snappy", label: "Быстрая" },
                                        { id: "bouncy", label: "Пружинистая" },
                                        { id: "gentle", label: "Мягкая" }
                                    ]
                                    currentId: ConfigService.animationEasing
                                    onSelected: id => ConfigService.animationEasing = id
                                }
                            }
                        }

                        // Visual effect toggles card
                        SettingsCard {
                            title: "Отдельные эффекты"

                            ToggleRow {
                                label: "Увеличение иконок при наведении"
                                description: "Плавная волна увеличения в стиле macOS"
                                checked: ConfigService.enableMagnification
                                onToggled: v => ConfigService.enableMagnification = v
                            }

                            CardDivider {}

                            ToggleRow {
                                label: "Подпрыгивание при запуске"
                                description: "Анимация подпрыгивания иконки при открытии приложения"
                                checked: ConfigService.enableLaunchBounce
                                onToggled: v => ConfigService.enableLaunchBounce = v
                            }

                            CardDivider {}

                            ToggleRow {
                                label: "Всплывающие названия"
                                description: "Подпись приложения над иконкой при наведении"
                                checked: ConfigService.enableTooltips
                                onToggled: v => ConfigService.enableTooltips = v
                            }

                            CardDivider {}

                            ToggleRow {
                                label: "Индикаторы запущенных приложений"
                                description: "Точки активности и количества окон под иконками"
                                checked: ConfigService.enableRunningIndicators
                                onToggled: v => ConfigService.enableRunningIndicators = v
                            }

                            CardDivider {}

                            ToggleRow {
                                label: "Стеклянный блик рамки"
                                description: "Тонкий световой отблеск по верхнему краю панели"
                                checked: ConfigService.enableGlassHighlight
                                onToggled: v => ConfigService.enableGlassHighlight = v
                            }

                            CardDivider {}

                            ToggleRow {
                                label: "Размытие фона (Hyprland Blur)"
                                description: "Размывать обои и окна за полупрозрачной панелью"
                                checked: ConfigService.enableBlur
                                onToggled: v => ConfigService.enableBlur = v
                            }
                        }

                        // Palette & Pywal card
                        SettingsCard {
                            title: "Цветовая палитра"

                            SegmentedControl {
                                options: [
                                    { id: "pywal", label: "Pywal (автоматически)" },
                                    { id: "custom", label: "Собственная палитра" }
                                ]
                                currentId: ConfigService.themeMode
                                onSelected: id => ConfigService.themeMode = id
                            }

                            // Pywal live preview
                            ColumnLayout {
                                visible: ConfigService.themeMode === "pywal"
                                Layout.fillWidth: true
                                Layout.topMargin: 8
                                spacing: 10

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2
                                        Text {
                                            text: ThemeService.pywalAvailable
                                                ? "Pywal подключён и отслеживается в реальном времени"
                                                : "Файл ~/.cache/wal/colors.json не найден — активна резервная палитра"
                                            textFormat: Text.PlainText
                                            color: ThemeService.textPrimary
                                            font.family: ThemeService.fontFamily
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }
                                        Text {
                                            visible: ThemeService.wallpaperName.length > 0
                                            text: "Обои: " + ThemeService.wallpaperName + (ThemeService.isLightPalette ? " (светлая тема)" : " (тёмная тема)")
                                            textFormat: Text.PlainText
                                            color: ThemeService.textSecondary
                                            font.family: ThemeService.fontFamily
                                            font.pixelSize: 11
                                            elide: Text.ElideMiddle
                                            Layout.fillWidth: true
                                        }
                                    }

                                    ActionButton {
                                        label: "Обновить"
                                        primary: false
                                        onClicked: ThemeService.reloadPywal()
                                    }
                                }

                                // Live palette swatch bar
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Repeater {
                                        model: [
                                            { lbl: "Фон", col: ThemeService.walBackground },
                                            { lbl: "Текст", col: ThemeService.walForeground },
                                            { lbl: "Акцент", col: ThemeService.accent },
                                            { lbl: "C1", col: ThemeService.walColor1 },
                                            { lbl: "C2", col: ThemeService.walColor2 },
                                            { lbl: "C3", col: ThemeService.walColor3 },
                                            { lbl: "C4", col: ThemeService.walColor4 },
                                            { lbl: "C5", col: ThemeService.walColor5 },
                                            { lbl: "C6", col: ThemeService.walColor6 }
                                        ]

                                        ColumnLayout {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            spacing: 3

                                            Rectangle {
                                                Layout.fillWidth: true
                                                height: 24
                                                radius: 6
                                                color: modelData.col
                                                border.width: 1
                                                border.color: ThemeService.settingsCardBorder
                                            }

                                            Text {
                                                Layout.alignment: Qt.AlignHCenter
                                                text: modelData.lbl
                                                textFormat: Text.PlainText
                                                color: ThemeService.textMuted
                                                font.family: ThemeService.fontFamily
                                                font.pixelSize: 10
                                            }
                                        }
                                    }
                                }
                            }

                            // Custom palette editor
                            ColumnLayout {
                                visible: ConfigService.themeMode === "custom"
                                Layout.fillWidth: true
                                Layout.topMargin: 8
                                spacing: 10

                                Text {
                                    text: "Готовые пресеты"
                                    textFormat: Text.PlainText
                                    color: ThemeService.textSecondary
                                    font.family: ThemeService.fontFamily
                                    font.pixelSize: 12
                                }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Repeater {
                                        model: win.colorPresets

                                        Rectangle {
                                            required property var modelData
                                            width: presetRow.implicitWidth + 18
                                            height: 30
                                            radius: 8
                                            color: presetMouse.containsMouse ? ThemeService.controlHover : ThemeService.controlBg
                                            border.width: 1
                                            border.color: ThemeService.settingsCardBorder

                                            Row {
                                                id: presetRow
                                                anchors.centerIn: parent
                                                spacing: 6

                                                Rectangle {
                                                    width: 12; height: 12; radius: 6
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    color: modelData.bg
                                                    border.width: 1
                                                    border.color: modelData.accent
                                                }
                                                Rectangle {
                                                    width: 12; height: 12; radius: 6
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    color: modelData.accent
                                                }
                                                Text {
                                                    text: modelData.name
                                                    textFormat: Text.PlainText
                                                    color: ThemeService.textPrimary
                                                    font.family: ThemeService.fontFamily
                                                    font.pixelSize: 12
                                                }
                                            }

                                            MouseArea {
                                                id: presetMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    ConfigService.customBackground = modelData.bg;
                                                    ConfigService.customForeground = modelData.fg;
                                                    ConfigService.customAccent = modelData.accent;
                                                    ConfigService.customBorder = modelData.border;
                                                    ConfigService.customDanger = modelData.danger;
                                                }
                                            }
                                        }
                                    }
                                }

                                CardDivider {}

                                ColorEditRow {
                                    label: "Фон панели"
                                    hexValue: ConfigService.customBackground
                                    onHexChangedByUser: h => ConfigService.customBackground = h
                                }
                                ColorEditRow {
                                    label: "Цвет текста"
                                    hexValue: ConfigService.customForeground
                                    onHexChangedByUser: h => ConfigService.customForeground = h
                                }
                                ColorEditRow {
                                    label: "Акцентный цвет"
                                    hexValue: ConfigService.customAccent
                                    onHexChangedByUser: h => ConfigService.customAccent = h
                                }
                                ColorEditRow {
                                    label: "Цвет рамки"
                                    hexValue: ConfigService.customBorder
                                    onHexChangedByUser: h => ConfigService.customBorder = h
                                }
                                ColorEditRow {
                                    label: "Цвет предупреждений"
                                    hexValue: ConfigService.customDanger
                                    onHexChangedByUser: h => ConfigService.customDanger = h
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Item { Layout.fillWidth: true }
                            ActionButton {
                                label: "Сбросить внешний вид"
                                primary: false
                                onClicked: ConfigService.resetAppearance()
                            }
                        }
                    }
                }

                // -------------------------------------------------------------
                // TAB 2: ПОВЕДЕНИЕ
                // -------------------------------------------------------------
                ScrollView {
                    visible: win.currentTab === 2
                    anchors.fill: parent
                    anchors.margins: 22
                    clip: true
                    contentWidth: availableWidth

                    ColumnLayout {
                        width: parent.width
                        spacing: 16

                        PageHeader {
                            title: "Поведение"
                            subtitle: "Скрытие панели, выбор мониторов, полноэкранные приложения и автозапуск"
                        }

                        // Hide & reveal card
                        SettingsCard {
                            title: "Автоматическое и интеллектуальное скрытие"

                            ToggleRow {
                                label: "Показывать на пустых воркспейсах, скрывать при окнах"
                                description: "Dock всегда открыт на пустом рабочем столе и прячется, если на воркспейсе есть окна"
                                checked: ConfigService.hideWhenOccupied
                                onToggled: v => ConfigService.hideWhenOccupied = v
                            }

                            CardDivider {}

                            ToggleRow {
                                label: "Автоматическое скрытие (всегда)"
                                description: "Скрывать Dock даже на пустых воркспейсах, когда курсор вне панели"
                                checked: ConfigService.autoHide
                                onToggled: v => ConfigService.autoHide = v
                            }

                            CardDivider {}

                            ToggleRow {
                                label: "Интеллектуальное скрытие (Intellihide)"
                                description: "Скрывать Dock только если его перекрывает открытое окно"
                                checked: ConfigService.smartHide
                                onToggled: v => ConfigService.smartHide = v
                            }

                            CardDivider {}

                            ToggleRow {
                                label: "Появление при приближении курсора к краю экрана"
                                description: "Показывать скрытый Dock при подведении мыши к нижнему краю"
                                checked: ConfigService.revealOnEdge
                                onToggled: v => ConfigService.revealOnEdge = v
                            }

                            CardDivider {}

                            SliderRow {
                                label: "Задержка появления"
                                valueText: ConfigService.showDelayMs + " мс"
                                from: 0; to: 1000; stepSize: 20
                                value: ConfigService.showDelayMs
                                onMoved: v => ConfigService.showDelayMs = Math.round(v)
                            }

                            CardDivider {}

                            SliderRow {
                                label: "Задержка скрытия"
                                valueText: ConfigService.hideDelayMs + " мс"
                                from: 0; to: 2000; stepSize: 25
                                value: ConfigService.hideDelayMs
                                onMoved: v => ConfigService.hideDelayMs = Math.round(v)
                            }
                        }

                        // Monitor & fullscreen card
                        SettingsCard {
                            title: "Мониторы и полноэкранный режим"

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    text: "Отображение на мониторах"
                                    textFormat: Text.PlainText
                                    color: ThemeService.textPrimary
                                    font.family: ThemeService.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                }

                                SegmentedControl {
                                    options: [
                                        { id: "primary", label: "Основной" },
                                        { id: "focused", label: "Активный" },
                                        { id: "all", label: "Все" },
                                        { id: "specific", label: "Выбрать" }
                                    ]
                                    currentId: ConfigService.monitorMode
                                    onSelected: id => {
                                        ConfigService.monitorMode = id;
                                        if (id === "specific" && ConfigService.selectedMonitor.length === 0 && Quickshell.screens.length > 0) {
                                            ConfigService.selectedMonitor = Quickshell.screens[0].name;
                                        }
                                    }
                                }

                                // Connected monitors list when "specific" is selected
                                Flow {
                                    visible: ConfigService.monitorMode === "specific"
                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    spacing: 8

                                    Repeater {
                                        model: Quickshell.screens

                                        Rectangle {
                                            required property var modelData
                                            readonly property bool selected: ConfigService.selectedMonitor === modelData.name
                                            width: monTxt.implicitWidth + 22
                                            height: 32
                                            radius: 8
                                            color: selected
                                                ? ThemeService.accent
                                                : (monMouse.containsMouse ? ThemeService.controlHover : ThemeService.controlBg)

                                            Text {
                                                id: monTxt
                                                anchors.centerIn: parent
                                                text: modelData.name + "  ·  " + modelData.width + "×" + modelData.height
                                                textFormat: Text.PlainText
                                                color: selected ? ThemeService.accentText : ThemeService.textPrimary
                                                font.family: ThemeService.fontFamily
                                                font.pixelSize: 12
                                                font.weight: selected ? Font.DemiBold : Font.Normal
                                            }

                                            MouseArea {
                                                id: monMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: ConfigService.selectedMonitor = modelData.name
                                            }
                                        }
                                    }
                                }
                            }

                            CardDivider {}

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    text: "Поведение при полноэкранных приложениях"
                                    textFormat: Text.PlainText
                                    color: ThemeService.textPrimary
                                    font.family: ThemeService.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                }

                                SegmentedControl {
                                    options: [
                                        { id: "hide", label: "Скрывать" },
                                        { id: "below", label: "Под окном" },
                                        { id: "overlay", label: "Поверх всего" }
                                    ]
                                    currentId: ConfigService.fullscreenBehavior
                                    onSelected: id => ConfigService.fullscreenBehavior = id
                                }
                            }
                        }

                        // System / Autostart card
                        SettingsCard {
                            title: "Интеграция с Hyprland"

                            ToggleRow {
                                label: "Автоматический запуск вместе с Hyprland"
                                description: ConfigService.autostartBusy
                                    ? "Применение…"
                                    : (ConfigService.autostartStatusText || "Создаёт пользовательский systemd unit для hyprland-session.target")
                                checked: ConfigService.autostart
                                enabled: !ConfigService.autostartBusy
                                onToggled: v => ConfigService.setAutostartEnabled(v)
                            }

                            CardDivider {}

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    text: "Действие при клике по иконке"
                                    textFormat: Text.PlainText
                                    color: ThemeService.textPrimary
                                    font.family: ThemeService.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                }

                                SegmentedControl {
                                    options: [
                                        { id: "focus-or-launch", label: "Фокус / переключение окон" },
                                        { id: "launch", label: "Всегда новое окно" }
                                    ]
                                    currentId: ConfigService.clickAction
                                    onSelected: id => ConfigService.clickAction = id
                                }
                            }

                            CardDivider {}

                            ToggleRow {
                                label: "Резервировать место на экране (exclusiveZone)"
                                description: "Тайлинговые окна не будут заходить под Dock (отключается при автоскрытии)"
                                checked: ConfigService.reserveSpace
                                enabled: !ConfigService.autoHide && !ConfigService.hideWhenOccupied && !ConfigService.smartHide
                                onToggled: v => ConfigService.reserveSpace = v
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Item { Layout.fillWidth: true }
                            ActionButton {
                                label: "Сбросить поведение"
                                primary: false
                                onClicked: ConfigService.resetBehavior()
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // Reusable macOS-Style Settings Controls
    // =========================================================================
    component SidebarItem: Rectangle {
        id: sbItem
        property string iconGlyph: ""
        property string label: ""
        property bool active: false
        signal clicked()

        Layout.fillWidth: true
        height: 36
        radius: 9
        color: active
            ? ThemeService.accentSoft
            : (sbMouse.containsMouse ? ThemeService.controlBg : "transparent")

        Behavior on color { ColorAnimation { duration: ConfigService.duration(130); easing.type: Easing.OutCubic } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 11
            anchors.rightMargin: 11
            spacing: 10

            Text {
                text: sbItem.iconGlyph
                textFormat: Text.PlainText
                color: sbItem.active ? ThemeService.accent : ThemeService.textSecondary
                font.family: ThemeService.fontFamily
                font.pixelSize: 14
            }

            Text {
                Layout.fillWidth: true
                text: sbItem.label
                textFormat: Text.PlainText
                color: sbItem.active ? ThemeService.textPrimary : ThemeService.textSecondary
                font.family: ThemeService.fontFamily
                font.pixelSize: 13
                font.weight: sbItem.active ? Font.DemiBold : Font.Normal
            }
        }

        MouseArea {
            id: sbMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: sbItem.clicked()
        }
    }

    component PageHeader: ColumnLayout {
        property string title: ""
        property string subtitle: ""
        Layout.fillWidth: true
        spacing: 3

        Text {
            text: parent.title
            textFormat: Text.PlainText
            color: ThemeService.textPrimary
            font.family: ThemeService.fontFamily
            font.pixelSize: 20
            font.weight: Font.Bold
        }

        Text {
            Layout.fillWidth: true
            text: parent.subtitle
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            color: ThemeService.textSecondary
            font.family: ThemeService.fontFamily
            font.pixelSize: 12
        }
    }

    component SettingsCard: ColumnLayout {
        id: cardWrap
        property string title: ""
        default property alias body: cardBody.data
        Layout.fillWidth: true
        spacing: 7

        Text {
            visible: cardWrap.title.length > 0
            text: cardWrap.title
            textFormat: Text.PlainText
            color: ThemeService.textSecondary
            font.family: ThemeService.fontFamily
            font.pixelSize: 12
            font.weight: Font.DemiBold
            Layout.leftMargin: 4
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: cardBody.implicitHeight + 24
            radius: 12
            color: ThemeService.settingsCardBg
            border.width: 1
            border.color: ThemeService.settingsCardBorder

            ColumnLayout {
                id: cardBody
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8
            }
        }
    }

    component CardDivider: Rectangle {
        Layout.fillWidth: true
        height: 1
        color: ThemeService.settingsCardBorder
    }

    component ToggleRow: RowLayout {
        id: tRow
        property string label: ""
        property string description: ""
        property bool checked: false
        signal toggled(bool value)

        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: tRow.label
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                color: ThemeService.textPrimary
                font.family: ThemeService.fontFamily
                font.pixelSize: 13
                font.weight: Font.Medium
            }

            Text {
                visible: tRow.description.length > 0
                Layout.fillWidth: true
                text: tRow.description
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                color: ThemeService.textMuted
                font.family: ThemeService.fontFamily
                font.pixelSize: 11
            }
        }

        // Sleek macOS toggle pill
        Rectangle {
            id: swTrack
            Layout.preferredWidth: 42
            Layout.preferredHeight: 24
            radius: 12
            color: tRow.checked ? ThemeService.accent : ThemeService.controlBg
            border.width: 1
            border.color: tRow.checked ? ThemeService.accent : ThemeService.settingsCardBorder
            opacity: tRow.enabled ? 1.0 : 0.45

            Behavior on color { ColorAnimation { duration: ConfigService.duration(170); easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: ConfigService.duration(170); easing.type: Easing.OutCubic } }

            Rectangle {
                width: 18
                height: 18
                radius: 9
                anchors.verticalCenter: parent.verticalCenter
                x: tRow.checked ? (swTrack.width - width - 3) : 3
                color: tRow.checked ? ThemeService.accentText : ThemeService.textPrimary

                Behavior on x {
                    NumberAnimation {
                        duration: ConfigService.duration(190)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: ConfigService.easeShowCurve
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                enabled: tRow.enabled
                onClicked: tRow.toggled(!tRow.checked)
            }
        }
    }

    component SliderRow: ColumnLayout {
        id: sRow
        property string label: ""
        property string valueText: ""
        property real from: 0
        property real to: 100
        property real stepSize: 1
        property real value: 0
        signal moved(real newValue)

        Layout.fillWidth: true
        spacing: 6

        RowLayout {
            Layout.fillWidth: true

            Text {
                Layout.fillWidth: true
                text: sRow.label
                textFormat: Text.PlainText
                color: ThemeService.textPrimary
                font.family: ThemeService.fontFamily
                font.pixelSize: 13
                font.weight: Font.Medium
            }

            Rectangle {
                radius: 6
                color: ThemeService.controlBg
                implicitWidth: Math.max(48, valLbl.implicitWidth + 14)
                implicitHeight: 22

                Text {
                    id: valLbl
                    anchors.centerIn: parent
                    text: sRow.valueText
                    textFormat: Text.PlainText
                    color: ThemeService.accent
                    font.family: ThemeService.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }
            }
        }

        Slider {
            id: sl
            Layout.fillWidth: true
            from: sRow.from
            to: sRow.to
            stepSize: sRow.stepSize
            value: sRow.value
            onMoved: sRow.moved(value)

            background: Rectangle {
                x: sl.leftPadding
                y: sl.topPadding + sl.availableHeight / 2 - height / 2
                width: sl.availableWidth
                height: 5
                radius: 2.5
                color: ThemeService.controlBg

                Rectangle {
                    width: sl.visualPosition * parent.width
                    height: parent.height
                    radius: 2.5
                    color: ThemeService.accent
                }
            }

            handle: Rectangle {
                x: sl.leftPadding + sl.visualPosition * (sl.availableWidth - width)
                y: sl.topPadding + sl.availableHeight / 2 - height / 2
                width: 16
                height: 16
                radius: 8
                color: ThemeService.textPrimary
                border.width: 2
                border.color: ThemeService.accent
                scale: sl.pressed ? 1.15 : (sl.hovered ? 1.06 : 1.0)

                Behavior on scale {
                    NumberAnimation {
                        duration: ConfigService.duration(130)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: ConfigService.easeShowCurve
                    }
                }
            }
        }
    }

    component SegmentedControl: Rectangle {
        id: seg
        property var options: []
        property string currentId: ""
        signal selected(string id)

        readonly property int selectedIndex: {
            for (let i = 0; i < options.length; i++) {
                if (options[i] && options[i].id === currentId)
                    return i;
            }
            return -1;
        }

        Layout.fillWidth: true
        height: 34
        radius: 9
        color: ThemeService.controlBg
        border.width: 1
        border.color: ThemeService.settingsCardBorder

        // Smooth sliding active pill indicator
        Rectangle {
            readonly property int cnt: Math.max(1, seg.options.length)
            readonly property real innerW: Math.max(0, seg.width - 6)
            readonly property real slotW: (innerW - (cnt - 1) * 3) / cnt
            visible: seg.selectedIndex >= 0
            y: 3
            height: seg.height - 6
            width: slotW
            x: 3 + Math.max(0, seg.selectedIndex) * (slotW + 3)
            radius: 7
            color: ThemeService.accent

            Behavior on x {
                NumberAnimation {
                    duration: ConfigService.duration(220)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: ConfigService.easeShowCurve
                }
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 3
            spacing: 3

            Repeater {
                model: seg.options

                Rectangle {
                    required property var modelData
                    readonly property bool isSelected: seg.currentId === modelData.id

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 7
                    color: (!isSelected && segMouse.containsMouse) ? ThemeService.controlHover : "transparent"

                    Behavior on color { ColorAnimation { duration: ConfigService.duration(120); easing.type: Easing.OutCubic } }

                    Text {
                        anchors.centerIn: parent
                        text: modelData.label
                        textFormat: Text.PlainText
                        color: isSelected ? ThemeService.accentText : ThemeService.textSecondary
                        font.family: ThemeService.fontFamily
                        font.pixelSize: 12
                        font.weight: isSelected ? Font.DemiBold : Font.Normal

                        Behavior on color { ColorAnimation { duration: ConfigService.duration(140); easing.type: Easing.OutCubic } }
                    }

                    MouseArea {
                        id: segMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: seg.selected(modelData.id)
                    }
                }
            }
        }
    }

    component ActionButton: Rectangle {
        id: aBtn
        property string label: ""
        property bool primary: false
        signal clicked()

        implicitWidth: btnTxt.implicitWidth + 24
        height: 32
        radius: 8
        color: primary
            ? (aMouse.containsMouse ? Qt.lighter(ThemeService.accent, 1.1) : ThemeService.accent)
            : (aMouse.containsMouse ? ThemeService.controlHover : ThemeService.controlBg)
        border.width: primary ? 0 : 1
        border.color: ThemeService.settingsCardBorder
        scale: aMouse.pressed ? 0.96 : 1.0

        Behavior on scale {
            NumberAnimation {
                duration: ConfigService.duration(110)
                easing.type: Easing.OutCubic
            }
        }
        Behavior on color { ColorAnimation { duration: ConfigService.duration(120); easing.type: Easing.OutCubic } }

        Text {
            id: btnTxt
            anchors.centerIn: parent
            text: aBtn.label
            textFormat: Text.PlainText
            color: aBtn.primary ? ThemeService.accentText : ThemeService.textPrimary
            font.family: ThemeService.fontFamily
            font.pixelSize: 12
            font.weight: Font.Medium
        }

        MouseArea {
            id: aMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: aBtn.clicked()
        }
    }

    component MiniIconButton: Rectangle {
        id: mBtn
        property string glyph: ""
        property bool destructive: false
        signal clicked()

        width: 28
        height: 28
        radius: 7
        opacity: enabled ? 1.0 : 0.35
        color: mMouse.containsMouse
            ? (destructive ? ThemeService.dangerSoft : ThemeService.controlHover)
            : ThemeService.controlBg
        scale: mMouse.pressed ? 0.92 : 1.0

        Behavior on color { ColorAnimation { duration: ConfigService.duration(120); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: ConfigService.duration(110); easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: ConfigService.duration(140); easing.type: Easing.OutCubic } }

        Text {
            anchors.centerIn: parent
            text: mBtn.glyph
            textFormat: Text.PlainText
            color: mBtn.destructive && mMouse.containsMouse ? ThemeService.danger : ThemeService.textPrimary
            font.family: ThemeService.fontFamily
            font.pixelSize: 12
        }

        MouseArea {
            id: mMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            enabled: mBtn.enabled
            onClicked: mBtn.clicked()
        }
    }

    component FormField: ColumnLayout {
        id: fField
        property string label: ""
        property string placeholder: ""
        property string value: ""
        signal edited(string text)

        Layout.fillWidth: true
        spacing: 4

        Text {
            text: fField.label
            textFormat: Text.PlainText
            color: ThemeService.textSecondary
            font.family: ThemeService.fontFamily
            font.pixelSize: 12
        }

        Rectangle {
            Layout.fillWidth: true
            height: 34
            radius: 8
            color: ThemeService.controlBg
            border.width: 1
            border.color: fInput.activeFocus ? ThemeService.accent : ThemeService.settingsCardBorder

            Behavior on border.color { ColorAnimation { duration: ConfigService.duration(140); easing.type: Easing.OutCubic } }

            TextInput {
                id: fInput
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                verticalAlignment: TextInput.AlignVCenter
                text: fField.value
                onTextEdited: fField.edited(text)
                color: ThemeService.textPrimary
                selectionColor: ThemeService.accent
                selectedTextColor: ThemeService.accentText
                font.family: ThemeService.fontFamily
                font.pixelSize: 12
                clip: true

                Text {
                    visible: fInput.text.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: fField.placeholder
                    textFormat: Text.PlainText
                    color: ThemeService.textMuted
                    font.family: ThemeService.fontFamily
                    font.pixelSize: 12
                }
            }
        }
    }

    component ColorEditRow: RowLayout {
        id: cRow
        property string label: ""
        property string hexValue: "#161821"
        signal hexChangedByUser(string hex)

        Layout.fillWidth: true
        spacing: 10

        Rectangle {
            width: 24
            height: 24
            radius: 6
            color: ThemeService.safeColor(cRow.hexValue, "#161821")
            border.width: 1
            border.color: ThemeService.settingsCardBorder
        }

        Text {
            Layout.fillWidth: true
            text: cRow.label
            textFormat: Text.PlainText
            color: ThemeService.textPrimary
            font.family: ThemeService.fontFamily
            font.pixelSize: 12
        }

        Rectangle {
            width: 102
            height: 28
            radius: 7
            color: ThemeService.controlBg
            border.width: 1
            border.color: hexInput.activeFocus ? ThemeService.accent : ThemeService.settingsCardBorder

            Behavior on border.color { ColorAnimation { duration: ConfigService.duration(140); easing.type: Easing.OutCubic } }

            TextInput {
                id: hexInput
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                text: cRow.hexValue
                color: ThemeService.textPrimary
                font.family: "monospace"
                font.pixelSize: 12
                maximumLength: 7
                onEditingFinished: {
                    const s = text.trim();
                    if (/^#[0-9a-fA-F]{6}$/.test(s)) {
                        cRow.hexChangedByUser(s);
                    } else {
                        text = cRow.hexValue;
                    }
                }
            }
        }
    }
}
