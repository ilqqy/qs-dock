pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // XDG-compliant configuration paths
    readonly property string homeDir: Quickshell.env("HOME") || "/tmp"
    readonly property string configHome: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        return (xdg && xdg.length > 0) ? xdg : (homeDir + "/.config");
    }
    readonly property string configDir: configHome + "/qs-dock"
    readonly property string configPath: configDir + "/config.json"

    // Lifecycle state
    property bool loaded: false
    property bool needsDefaultPins: false
    property bool _suppressSave: true
    property bool _dirEnsured: false
    property string _lastSavedJson: ""

    // -------------------------------------------------------------------------
    // Applications settings
    // -------------------------------------------------------------------------
    // Array of pinned objects:
    //   { type: "desktop", id: "<desktop-id>" }
    //   { type: "custom", id: "custom-<ts>", name: "...", exec: "...", icon: "...", wmClass: "..." }
    property var pinnedApps: []
    property bool showOnlyPinned: false
    property bool showRunningUnpinned: true
    property bool showSeparator: true
    property bool showDownloads: true
    property bool showTrash: true

    // -------------------------------------------------------------------------
    // Appearance settings
    // -------------------------------------------------------------------------
    property int iconSize: 48
    property int iconSpacing: 6
    property real backgroundOpacity: 0.64
    property int cornerRadius: 20
    property real borderWidth: 1.0
    property int bottomMargin: 10
    property real magnificationScale: 1.52
    property real magnificationRadius: 2.3
    property real animationSpeed: 1.0
    // Animation easing preset: "smooth" | "snappy" | "bouncy" | "gentle"
    property string animationEasing: "smooth"

    // Individual visual effect toggles
    property bool enableMagnification: true
    property bool enableLaunchBounce: true
    property bool enableTooltips: true
    property bool enableRunningIndicators: true
    property bool enableGlassHighlight: true
    property bool enableBlur: true

    // Theme mode: "pywal" | "custom"
    property string themeMode: "pywal"
    property string customBackground: "#161821"
    property string customForeground: "#eef1f8"
    property string customAccent: "#7aa2f7"
    property string customBorder: "#ffffff"
    property string customDanger: "#f7768e"

    // -------------------------------------------------------------------------
    // Behavior settings
    // -------------------------------------------------------------------------
    property bool autoHide: false
    property bool hideWhenOccupied: true
    property bool smartHide: false
    property bool revealOnEdge: true
    property int showDelayMs: 110
    property int hideDelayMs: 420

    // Monitor selection: "primary" | "focused" | "all" | "specific"
    property string monitorMode: "primary"
    property string selectedMonitor: ""

    // Fullscreen behavior: "hide" | "below" | "overlay"
    property string fullscreenBehavior: "hide"

    // Click behavior: "focus-or-launch" | "launch"
    property string clickAction: "focus-or-launch"

    // Optional exclusive screen space reservation (disabled when autoHide/smartHide active)
    property bool reserveSpace: false

    // Hyprland autostart (managed via user systemd unit bound to hyprland-session.target)
    property bool autostart: false
    property bool autostartBusy: false
    property string autostartStatusText: ""

    // Global UI state (not persisted)
    property bool settingsOpen: false
    property bool settingsStartInPicker: false
    property bool forceHidden: false

    // -------------------------------------------------------------------------
    // Helpers & Clamping
    // -------------------------------------------------------------------------
    function clamp(val, lo, hi) {
        return Math.max(lo, Math.min(hi, val));
    }

    function duration(baseMs) {
        const speed = clamp(root.animationSpeed, 0.25, 3.0);
        return Math.max(16, Math.round(baseMs / speed));
    }

    // Shared easing curves & spring parameters driven by animationEasing
    readonly property var easeShowCurve: {
        if (root.animationEasing === "snappy") return [0.20, 1.0, 0.25, 1.0, 1.0, 1.0];
        if (root.animationEasing === "bouncy") return [0.22, 1.12, 0.36, 1.0, 1.0, 1.0];
        if (root.animationEasing === "gentle") return [0.12, 0.96, 0.24, 1.0, 1.0, 1.0];
        return [0.16, 1.0, 0.30, 1.0, 1.0, 1.0];
    }

    readonly property var easeHideCurve: {
        if (root.animationEasing === "snappy") return [0.40, 0.0, 0.25, 1.0, 1.0, 1.0];
        if (root.animationEasing === "bouncy") return [0.45, 0.0, 0.25, 1.0, 1.0, 1.0];
        if (root.animationEasing === "gentle") return [0.38, 0.0, 0.22, 1.0, 1.0, 1.0];
        return [0.40, 0.0, 0.20, 1.0, 1.0, 1.0];
    }

    readonly property var easePopupOpenCurve: {
        if (root.animationEasing === "snappy") return [0.20, 1.04, 0.30, 1.0, 1.0, 1.0];
        if (root.animationEasing === "bouncy") return [0.20, 1.18, 0.34, 1.0, 1.0, 1.0];
        if (root.animationEasing === "gentle") return [0.16, 1.0, 0.28, 1.0, 1.0, 1.0];
        return [0.22, 1.06, 0.36, 1.0, 1.0, 1.0];
    }

    readonly property real springOmega: {
        const speed = clamp(root.animationSpeed, 0.25, 3.0);
        let base = 24.0;
        if (root.animationEasing === "snappy") base = 34.0;
        else if (root.animationEasing === "bouncy") base = 26.0;
        else if (root.animationEasing === "gentle") base = 16.5;
        return base * speed;
    }

    readonly property real springZeta: {
        if (root.animationEasing === "bouncy") return 0.72;
        return 1.0;
    }

    function serialize() {
        return JSON.stringify({
            version: 1,
            apps: {
                pinnedApps: root.pinnedApps,
                showOnlyPinned: root.showOnlyPinned,
                showRunningUnpinned: root.showRunningUnpinned,
                showSeparator: root.showSeparator,
                showDownloads: root.showDownloads,
                showTrash: root.showTrash
            },
            appearance: {
                iconSize: root.iconSize,
                iconSpacing: root.iconSpacing,
                backgroundOpacity: Number(root.backgroundOpacity.toFixed(3)),
                cornerRadius: root.cornerRadius,
                borderWidth: Number(root.borderWidth.toFixed(2)),
                bottomMargin: root.bottomMargin,
                magnificationScale: Number(root.magnificationScale.toFixed(3)),
                magnificationRadius: Number(root.magnificationRadius.toFixed(2)),
                animationSpeed: Number(root.animationSpeed.toFixed(2)),
                animationEasing: root.animationEasing,
                enableMagnification: root.enableMagnification,
                enableLaunchBounce: root.enableLaunchBounce,
                enableTooltips: root.enableTooltips,
                enableRunningIndicators: root.enableRunningIndicators,
                enableGlassHighlight: root.enableGlassHighlight,
                enableBlur: root.enableBlur,
                themeMode: root.themeMode,
                customBackground: root.customBackground,
                customForeground: root.customForeground,
                customAccent: root.customAccent,
                customBorder: root.customBorder,
                customDanger: root.customDanger
            },
            behavior: {
                autoHide: root.autoHide,
                hideWhenOccupied: root.hideWhenOccupied,
                smartHide: root.smartHide,
                revealOnEdge: root.revealOnEdge,
                showDelayMs: root.showDelayMs,
                hideDelayMs: root.hideDelayMs,
                monitorMode: root.monitorMode,
                selectedMonitor: root.selectedMonitor,
                fullscreenBehavior: root.fullscreenBehavior,
                clickAction: root.clickAction,
                reserveSpace: root.reserveSpace
            }
        }, null, 2) + "\n";
    }

    function applyJson(raw) {
        if (!raw || raw.trim().length === 0) {
            root.needsDefaultPins = true;
            root.loaded = true;
            root._suppressSave = false;
            return;
        }
        try {
            const data = JSON.parse(raw);
            root._suppressSave = true;

            const apps = data.apps || {};
            if (Array.isArray(apps.pinnedApps)) {
                const cleaned = [];
                for (let i = 0; i < apps.pinnedApps.length; i++) {
                    const entry = apps.pinnedApps[i];
                    if (typeof entry === "string" && entry.length > 0) {
                        cleaned.push({ type: "desktop", id: entry });
                    } else if (entry && typeof entry === "object" && entry.id) {
                        if (entry.type === "custom") {
                            cleaned.push({
                                type: "custom",
                                id: String(entry.id),
                                name: String(entry.name || entry.exec || "App"),
                                exec: String(entry.exec || ""),
                                icon: String(entry.icon || ""),
                                wmClass: String(entry.wmClass || "")
                            });
                        } else {
                            cleaned.push({ type: "desktop", id: String(entry.id) });
                        }
                    }
                }
                root.pinnedApps = cleaned;
                root.needsDefaultPins = false;
            } else {
                root.needsDefaultPins = true;
            }

            if (typeof apps.showOnlyPinned === "boolean") root.showOnlyPinned = apps.showOnlyPinned;
            if (typeof apps.showRunningUnpinned === "boolean") root.showRunningUnpinned = apps.showRunningUnpinned;
            if (typeof apps.showSeparator === "boolean") root.showSeparator = apps.showSeparator;
            if (typeof apps.showDownloads === "boolean") root.showDownloads = apps.showDownloads;
            if (typeof apps.showTrash === "boolean") root.showTrash = apps.showTrash;

            const app = data.appearance || {};
            if (typeof app.iconSize === "number") root.iconSize = Math.round(clamp(app.iconSize, 28, 84));
            if (typeof app.iconSpacing === "number") root.iconSpacing = Math.round(clamp(app.iconSpacing, 0, 24));
            if (typeof app.backgroundOpacity === "number") root.backgroundOpacity = clamp(app.backgroundOpacity, 0.1, 1.0);
            if (typeof app.cornerRadius === "number") root.cornerRadius = Math.round(clamp(app.cornerRadius, 0, 40));
            if (typeof app.borderWidth === "number") root.borderWidth = clamp(app.borderWidth, 0, 4);
            if (typeof app.bottomMargin === "number") root.bottomMargin = Math.round(clamp(app.bottomMargin, 0, 48));
            if (typeof app.magnificationScale === "number") root.magnificationScale = clamp(app.magnificationScale, 1.0, 2.2);
            if (typeof app.magnificationRadius === "number") root.magnificationRadius = clamp(app.magnificationRadius, 1.0, 5.0);
            if (typeof app.animationSpeed === "number") root.animationSpeed = clamp(app.animationSpeed, 0.3, 2.5);
            if (["smooth", "snappy", "bouncy", "gentle"].indexOf(app.animationEasing) >= 0) root.animationEasing = app.animationEasing;
            if (typeof app.enableMagnification === "boolean") root.enableMagnification = app.enableMagnification;
            if (typeof app.enableLaunchBounce === "boolean") root.enableLaunchBounce = app.enableLaunchBounce;
            if (typeof app.enableTooltips === "boolean") root.enableTooltips = app.enableTooltips;
            if (typeof app.enableRunningIndicators === "boolean") root.enableRunningIndicators = app.enableRunningIndicators;
            if (typeof app.enableGlassHighlight === "boolean") root.enableGlassHighlight = app.enableGlassHighlight;
            if (typeof app.enableBlur === "boolean") root.enableBlur = app.enableBlur;
            if (app.themeMode === "pywal" || app.themeMode === "custom") root.themeMode = app.themeMode;
            if (typeof app.customBackground === "string") root.customBackground = app.customBackground;
            if (typeof app.customForeground === "string") root.customForeground = app.customForeground;
            if (typeof app.customAccent === "string") root.customAccent = app.customAccent;
            if (typeof app.customBorder === "string") root.customBorder = app.customBorder;
            if (typeof app.customDanger === "string") root.customDanger = app.customDanger;

            const beh = data.behavior || {};
            if (typeof beh.autoHide === "boolean") root.autoHide = beh.autoHide;
            if (typeof beh.hideWhenOccupied === "boolean") root.hideWhenOccupied = beh.hideWhenOccupied;
            if (typeof beh.smartHide === "boolean") root.smartHide = beh.smartHide;
            if (typeof beh.revealOnEdge === "boolean") root.revealOnEdge = beh.revealOnEdge;
            if (typeof beh.showDelayMs === "number") root.showDelayMs = Math.round(clamp(beh.showDelayMs, 0, 1000));
            if (typeof beh.hideDelayMs === "number") root.hideDelayMs = Math.round(clamp(beh.hideDelayMs, 0, 2000));
            if (["primary", "focused", "all", "specific"].indexOf(beh.monitorMode) >= 0) root.monitorMode = beh.monitorMode;
            if (typeof beh.selectedMonitor === "string") root.selectedMonitor = beh.selectedMonitor;
            if (["hide", "below", "overlay"].indexOf(beh.fullscreenBehavior) >= 0) root.fullscreenBehavior = beh.fullscreenBehavior;
            if (["focus-or-launch", "launch"].indexOf(beh.clickAction) >= 0) root.clickAction = beh.clickAction;
            if (typeof beh.reserveSpace === "boolean") root.reserveSpace = beh.reserveSpace;

            root._lastSavedJson = raw;
            root.loaded = true;
            root._suppressSave = false;
        } catch (e) {
            console.warn("qs-dock: failed to parse config.json:", e);
            root.loaded = true;
            root._suppressSave = false;
        }
    }

    function scheduleSave() {
        if (root._suppressSave || !root.loaded)
            return;
        saveTimer.restart();
    }

    function saveNow() {
        if (root._suppressSave || !root.loaded)
            return;
        const json = root.serialize();
        if (json === root._lastSavedJson)
            return;
        root._lastSavedJson = json;
        if (!root._dirEnsured) {
            mkdirProc.pendingJson = json;
            mkdirProc.running = true;
        } else {
            configFile.setText(json);
        }
    }

    // -------------------------------------------------------------------------
    // Pinned app mutations (immediate + auto-saved)
    // -------------------------------------------------------------------------
    function isPinned(appId) {
        if (!appId) return false;
        const lower = String(appId).toLowerCase();
        for (let i = 0; i < root.pinnedApps.length; i++) {
            const p = root.pinnedApps[i];
            if (p && String(p.id).toLowerCase() === lower)
                return true;
        }
        return false;
    }

    function setInitialDefaultPins(entries) {
        if (!root.needsDefaultPins)
            return;
        root.needsDefaultPins = false;
        root.pinnedApps = entries.slice();
        root.scheduleSave();
    }

    function pinDesktopApp(appId) {
        if (!appId || root.isPinned(appId))
            return;
        const next = root.pinnedApps.slice();
        next.push({ type: "desktop", id: String(appId) });
        root.pinnedApps = next;
        root.scheduleSave();
    }

    function addCustomApp(name, execCmd, iconName, wmClass) {
        const cleanName = String(name || "").trim();
        const cleanExec = String(execCmd || "").trim();
        if (cleanExec.length === 0)
            return;
        const next = root.pinnedApps.slice();
        next.push({
            type: "custom",
            id: "custom-" + Date.now() + "-" + Math.floor(Math.random() * 1000),
            name: cleanName.length > 0 ? cleanName : cleanExec.split(" ")[0],
            exec: cleanExec,
            icon: String(iconName || "").trim(),
            wmClass: String(wmClass || "").trim()
        });
        root.pinnedApps = next;
        root.scheduleSave();
    }

    function updateCustomApp(id, name, execCmd, iconName, wmClass) {
        const next = root.pinnedApps.slice();
        for (let i = 0; i < next.length; i++) {
            if (next[i] && next[i].id === id && next[i].type === "custom") {
                next[i] = {
                    type: "custom",
                    id: id,
                    name: String(name || "").trim() || String(execCmd || "").trim(),
                    exec: String(execCmd || "").trim(),
                    icon: String(iconName || "").trim(),
                    wmClass: String(wmClass || "").trim()
                };
                root.pinnedApps = next;
                root.scheduleSave();
                return;
            }
        }
    }

    function unpinById(appId) {
        if (!appId) return;
        const lower = String(appId).toLowerCase();
        const next = root.pinnedApps.filter(p => p && String(p.id).toLowerCase() !== lower);
        if (next.length !== root.pinnedApps.length) {
            root.pinnedApps = next;
            root.scheduleSave();
        }
    }

    function removePinnedAt(index) {
        if (index < 0 || index >= root.pinnedApps.length)
            return;
        const next = root.pinnedApps.slice();
        next.splice(index, 1);
        root.pinnedApps = next;
        root.scheduleSave();
    }

    function movePinned(fromIndex, toIndex) {
        if (fromIndex === toIndex)
            return;
        if (fromIndex < 0 || fromIndex >= root.pinnedApps.length)
            return;
        if (toIndex < 0 || toIndex >= root.pinnedApps.length)
            return;
        const next = root.pinnedApps.slice();
        const moved = next.splice(fromIndex, 1)[0];
        next.splice(toIndex, 0, moved);
        root.pinnedApps = next;
        root.scheduleSave();
    }

    function resetAppearance() {
        root.iconSize = 48;
        root.iconSpacing = 6;
        root.backgroundOpacity = 0.64;
        root.cornerRadius = 20;
        root.borderWidth = 1.0;
        root.bottomMargin = 10;
        root.magnificationScale = 1.52;
        root.magnificationRadius = 2.3;
        root.animationSpeed = 1.0;
        root.animationEasing = "smooth";
        root.enableMagnification = true;
        root.enableLaunchBounce = true;
        root.enableTooltips = true;
        root.enableRunningIndicators = true;
        root.enableGlassHighlight = true;
        root.enableBlur = true;
        root.themeMode = "pywal";
        root.customBackground = "#161821";
        root.customForeground = "#eef1f8";
        root.customAccent = "#7aa2f7";
        root.customBorder = "#ffffff";
        root.customDanger = "#f7768e";
        root.scheduleSave();
    }

    function resetBehavior() {
        root.autoHide = false;
        root.hideWhenOccupied = true;
        root.smartHide = false;
        root.revealOnEdge = true;
        root.showDelayMs = 110;
        root.hideDelayMs = 420;
        root.monitorMode = "primary";
        root.selectedMonitor = "";
        root.fullscreenBehavior = "hide";
        root.clickAction = "focus-or-launch";
        root.reserveSpace = false;
        root.scheduleSave();
    }

    // -------------------------------------------------------------------------
    // Auto-save bindings for all persisted properties
    // -------------------------------------------------------------------------
    onShowOnlyPinnedChanged: {
        if (showOnlyPinned && showRunningUnpinned)
            showRunningUnpinned = false;
        scheduleSave();
    }
    onShowRunningUnpinnedChanged: {
        if (showRunningUnpinned && showOnlyPinned)
            showOnlyPinned = false;
        scheduleSave();
    }
    onShowSeparatorChanged: scheduleSave()
    onShowDownloadsChanged: scheduleSave()
    onShowTrashChanged: scheduleSave()
    onIconSizeChanged: scheduleSave()
    onIconSpacingChanged: scheduleSave()
    onBackgroundOpacityChanged: scheduleSave()
    onCornerRadiusChanged: scheduleSave()
    onBorderWidthChanged: scheduleSave()
    onBottomMarginChanged: scheduleSave()
    onMagnificationScaleChanged: scheduleSave()
    onMagnificationRadiusChanged: scheduleSave()
    onAnimationSpeedChanged: scheduleSave()
    onAnimationEasingChanged: scheduleSave()
    onEnableMagnificationChanged: scheduleSave()
    onEnableLaunchBounceChanged: scheduleSave()
    onEnableTooltipsChanged: scheduleSave()
    onEnableRunningIndicatorsChanged: scheduleSave()
    onEnableGlassHighlightChanged: scheduleSave()
    onEnableBlurChanged: scheduleSave()
    onThemeModeChanged: scheduleSave()
    onCustomBackgroundChanged: scheduleSave()
    onCustomForegroundChanged: scheduleSave()
    onCustomAccentChanged: scheduleSave()
    onCustomBorderChanged: scheduleSave()
    onCustomDangerChanged: scheduleSave()
    onAutoHideChanged: {
        if (autoHide && hideWhenOccupied)
            hideWhenOccupied = false;
        scheduleSave();
    }
    onHideWhenOccupiedChanged: {
        if (hideWhenOccupied && autoHide)
            autoHide = false;
        scheduleSave();
    }
    onSmartHideChanged: scheduleSave()
    onRevealOnEdgeChanged: scheduleSave()
    onShowDelayMsChanged: scheduleSave()
    onHideDelayMsChanged: scheduleSave()
    onMonitorModeChanged: scheduleSave()
    onSelectedMonitorChanged: scheduleSave()
    onFullscreenBehaviorChanged: scheduleSave()
    onClickActionChanged: scheduleSave()
    onReserveSpaceChanged: scheduleSave()

    // -------------------------------------------------------------------------
    // Hyprland Autostart (user systemd unit bound to hyprland-session.target)
    // -------------------------------------------------------------------------
    function refreshAutostartStatus() {
        if (!autostartCheckProc.running)
            autostartCheckProc.running = true;
    }

    function setAutostartEnabled(enable) {
        if (root.autostartBusy)
            return;
        root.autostartBusy = true;
        const shellDir = Quickshell.shellDir;
        const unitDir = root.configHome + "/systemd/user";
        const unitPath = unitDir + "/qs-dock.service";
        if (enable) {
            const script = [
                "set -e",
                "mkdir -p " + JSON.stringify(unitDir),
                "EXEC_BIN=$(command -v qs-dock || true)",
                "ICON_THEME=\"${QS_ICON_THEME:-}\"",
                "if [ -z \"$ICON_THEME\" ] && [ -r \"$HOME/.config/gtk-3.0/settings.ini\" ]; then ICON_THEME=$(awk -F= '/^gtk-icon-theme-name/{gsub(/[[:space:]]/,\"\",$2); print $2; exit}' \"$HOME/.config/gtk-3.0/settings.ini\"); fi",
                "if [ -n \"$EXEC_BIN\" ]; then",
                "  EXEC_CMD=\"$EXEC_BIN\"",
                "elif [ -f \"$HOME/qs-dock/shell.qml\" ]; then",
                "  QS_BIN=$(command -v quickshell || command -v qs)",
                "  EXEC_CMD=\"$QS_BIN --path $HOME/qs-dock --no-duplicate\"",
                "else",
                "  QS_BIN=$(command -v quickshell || command -v qs)",
                "  EXEC_CMD=\"$QS_BIN --path " + shellDir + " --no-duplicate\"",
                "fi",
                "ENV_LINE=\"\"",
                "if [ -n \"$ICON_THEME\" ]; then ENV_LINE=\"Environment=QS_ICON_THEME=$ICON_THEME\"; fi",
                "cat > " + JSON.stringify(unitPath) + " <<EOF",
                "[Unit]",
                "Description=QS Dock (macOS-style Wayland Dock)",
                "PartOf=hyprland-session.target",
                "After=hyprland-session.target",
                "",
                "[Service]",
                "Type=simple",
                "Environment=QSG_USE_SIMPLE_ANIMATION_DRIVER=1",
                "$ENV_LINE",
                "ExecStart=$EXEC_CMD",
                "Restart=on-failure",
                "RestartSec=2",
                "",
                "[Install]",
                "WantedBy=hyprland-session.target",
                "EOF",
                "systemctl --user daemon-reload",
                "systemctl --user enable qs-dock.service"
            ].join("\n");
            autostartToggleProc.targetState = true;
            autostartToggleProc.command = ["sh", "-c", script];
            autostartToggleProc.running = true;
        } else {
            const script = [
                "systemctl --user disable qs-dock.service 2>/dev/null || true",
                "rm -f " + JSON.stringify(unitPath),
                "systemctl --user daemon-reload || true"
            ].join("\n");
            autostartToggleProc.targetState = false;
            autostartToggleProc.command = ["sh", "-c", script];
            autostartToggleProc.running = true;
        }
    }

    // -------------------------------------------------------------------------
    // Internal I/O primitives
    // -------------------------------------------------------------------------
    Timer {
        id: saveTimer
        interval: 220
        repeat: false
        onTriggered: root.saveNow()
    }

    FileView {
        id: configFile
        path: root.configPath
        preload: true
        watchChanges: true
        atomicWrites: true
        printErrors: false

        onLoaded: {
            const txt = configFile.text();
            if (txt !== root._lastSavedJson)
                root.applyJson(txt);
        }

        onLoadFailed: error => {
            root.needsDefaultPins = true;
            root.loaded = true;
            root._suppressSave = false;
        }

        onFileChanged: configFile.reload()

        onSaveFailed: error => {
            if (!root._dirEnsured) {
                mkdirProc.pendingJson = root.serialize();
                mkdirProc.running = true;
            }
        }
    }

    Process {
        id: mkdirProc
        property string pendingJson: ""
        command: ["mkdir", "-p", root.configDir]
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                root._dirEnsured = true;
                if (pendingJson.length > 0) {
                    const j = pendingJson;
                    pendingJson = "";
                    configFile.setText(j);
                }
            }
        }
    }

    Process {
        id: autostartCheckProc
        command: ["sh", "-c", "systemctl --user is-enabled qs-dock.service 2>/dev/null || echo disabled"]
        stdout: StdioCollector {
            onStreamFinished: {
                const state = text.trim();
                root.autostart = (state === "enabled" || state === "static" || state === "linked");
                root.autostartStatusText = root.autostart
                    ? "Активен (systemd: hyprland-session.target)"
                    : "Отключён";
            }
        }
    }

    Process {
        id: autostartToggleProc
        property bool targetState: false
        onExited: (exitCode, exitStatus) => {
            root.autostartBusy = false;
            if (exitCode === 0) {
                root.autostart = targetState;
                root.autostartStatusText = targetState
                    ? "Активен (systemd: hyprland-session.target)"
                    : "Отключён";
            } else {
                root.autostartStatusText = "Ошибка настройки systemd user unit";
                root.refreshAutostartStatus();
            }
        }
    }

    Component.onCompleted: {
        refreshAutostartStatus();
    }
}
