pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Pywal cache location (XDG-compliant)
    readonly property string walPath: {
        const cache = Quickshell.env("XDG_CACHE_HOME");
        const base = (cache && cache.length > 0) ? cache : (ConfigService.homeDir + "/.cache");
        return base + "/wal/colors.json";
    }

    // Pywal status
    property bool pywalAvailable: false
    property string wallpaperPath: ""
    property string wallpaperName: ""

    // Raw fallback / loaded Pywal colors
    property color walBackground: "#161821"
    property color walForeground: "#eef1f8"
    property color walColor1: "#f7768e"
    property color walColor2: "#9ece6a"
    property color walColor3: "#e0af68"
    property color walColor4: "#7aa2f7"
    property color walColor5: "#bb9af7"
    property color walColor6: "#7dcfff"
    property color walColor8: "#565f89"

    // -------------------------------------------------------------------------
    // Color math & WCAG readability helpers
    // -------------------------------------------------------------------------
    function safeColor(hex, fallback) {
        if (!hex || typeof hex !== "string")
            return Qt.color(fallback);
        const s = hex.trim();
        if (!/^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(s))
            return Qt.color(fallback);
        return Qt.color(s);
    }

    function withAlpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, Math.max(0, Math.min(1, a)));
    }

    function mix(c1, c2, t) {
        const k = Math.max(0, Math.min(1, t));
        return Qt.rgba(
            c1.r + (c2.r - c1.r) * k,
            c1.g + (c2.g - c1.g) * k,
            c1.b + (c2.b - c1.b) * k,
            c1.a + (c2.a - c1.a) * k
        );
    }

    function linearizeChannel(v) {
        return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
    }

    function luminance(c) {
        return 0.2126 * linearizeChannel(c.r)
             + 0.7152 * linearizeChannel(c.g)
             + 0.0722 * linearizeChannel(c.b);
    }

    function contrastRatio(c1, c2) {
        const l1 = luminance(c1);
        const l2 = luminance(c2);
        const lighter = Math.max(l1, l2);
        const darker = Math.min(l1, l2);
        return (lighter + 0.05) / (darker + 0.05);
    }

    // Picks a legible foreground color on top of `bg` (guarantees >= 4.5:1)
    function ensureReadable(candidate, bg, fallbackLight, fallbackDark) {
        if (contrastRatio(candidate, bg) >= 4.5)
            return candidate;
        const light = Qt.color(fallbackLight || "#f5f7fb");
        const dark = Qt.color(fallbackDark || "#14161c");
        return contrastRatio(light, bg) >= contrastRatio(dark, bg) ? light : dark;
    }

    // Ensure accent stands out visibly on `bg` (>= 3.0:1)
    function ensureAccent(candidate, bg) {
        if (contrastRatio(candidate, bg) >= 3.2)
            return candidate;
        const target = isLightPalette ? Qt.color("#1a1d26") : Qt.color("#ffffff");
        let adjusted = candidate;
        for (let step = 0.2; step <= 0.85; step += 0.15) {
            adjusted = mix(candidate, target, step);
            if (contrastRatio(adjusted, bg) >= 3.2)
                return adjusted;
        }
        return adjusted;
    }

    // -------------------------------------------------------------------------
    // Active base colors (Pywal vs Custom)
    // -------------------------------------------------------------------------
    readonly property bool usePywal: ConfigService.themeMode === "pywal" && root.pywalAvailable

    readonly property color rawBg: usePywal
        ? root.walBackground
        : safeColor(ConfigService.customBackground, "#161821")

    readonly property color rawFg: usePywal
        ? root.walForeground
        : safeColor(ConfigService.customForeground, "#eef1f8")

    readonly property color rawAccent: usePywal
        ? (contrastRatio(root.walColor5, rawBg) >= contrastRatio(root.walColor4, rawBg)
            ? root.walColor5
            : root.walColor4)
        : safeColor(ConfigService.customAccent, "#7aa2f7")

    readonly property color rawBorderBase: usePywal
        ? (isLightPalette ? Qt.color("#14161c") : root.walColor6)
        : safeColor(ConfigService.customBorder, "#ffffff")

    readonly property color rawDanger: usePywal
        ? root.walColor1
        : safeColor(ConfigService.customDanger, "#f7768e")

    readonly property bool isLightPalette: luminance(rawBg) > 0.42

    // -------------------------------------------------------------------------
    // Animated semantic palette (smooth palette transitions!)
    // -------------------------------------------------------------------------
    readonly property int transitionMs: ConfigService.duration(420)

    property color dockBg: withAlpha(rawBg, ConfigService.backgroundOpacity)
    Behavior on dockBg { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color dockBorder: withAlpha(rawBorderBase, isLightPalette ? 0.22 : 0.20)
    Behavior on dockBorder { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color dockHighlightTop: isLightPalette
        ? withAlpha(Qt.color("#ffffff"), 0.55)
        : withAlpha(Qt.color("#ffffff"), 0.14)
    Behavior on dockHighlightTop { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color dockShadow: isLightPalette
        ? withAlpha(Qt.color("#000000"), 0.18)
        : withAlpha(Qt.color("#000000"), 0.42)
    Behavior on dockShadow { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color divider: withAlpha(textPrimary, isLightPalette ? 0.20 : 0.18)
    Behavior on divider { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color textPrimary: ensureReadable(rawFg, rawBg, "#f4f6fa", "#14161d")
    Behavior on textPrimary { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color textSecondary: withAlpha(textPrimary, 0.72)
    Behavior on textSecondary { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color textMuted: withAlpha(textPrimary, 0.46)
    Behavior on textMuted { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color accent: ensureAccent(rawAccent, rawBg)
    Behavior on accent { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color accentSoft: withAlpha(accent, isLightPalette ? 0.18 : 0.22)
    Behavior on accentSoft { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color accentText: contrastRatio(Qt.color("#ffffff"), accent) >= contrastRatio(Qt.color("#111318"), accent)
        ? Qt.color("#ffffff")
        : Qt.color("#111318")
    Behavior on accentText { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color danger: ensureAccent(rawDanger, rawBg)
    Behavior on danger { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color dangerSoft: withAlpha(danger, 0.18)
    Behavior on dangerSoft { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    // Running indicators
    property color indicatorActive: accent
    Behavior on indicatorActive { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color indicatorRunning: withAlpha(textPrimary, isLightPalette ? 0.70 : 0.78)
    Behavior on indicatorRunning { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    // Tooltip pill
    property color tooltipBg: withAlpha(
        isLightPalette ? mix(rawBg, Qt.color("#ffffff"), 0.25) : mix(rawBg, Qt.color("#000000"), 0.20),
        0.92
    )
    Behavior on tooltipBg { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color tooltipBorder: withAlpha(rawBorderBase, isLightPalette ? 0.18 : 0.22)
    Behavior on tooltipBorder { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    // Context menu surface
    property color menuBg: withAlpha(
        isLightPalette ? mix(rawBg, Qt.color("#ffffff"), 0.22) : mix(rawBg, Qt.color("#0b0c10"), 0.12),
        0.93
    )
    Behavior on menuBg { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color menuBorder: withAlpha(rawBorderBase, isLightPalette ? 0.20 : 0.24)
    Behavior on menuBorder { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color menuHover: withAlpha(accent, isLightPalette ? 0.16 : 0.22)
    Behavior on menuHover { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    // Settings window surfaces
    property color settingsBg: isLightPalette
        ? mix(rawBg, Qt.color("#f6f7fb"), 0.35)
        : mix(rawBg, Qt.color("#0d0f14"), 0.28)
    Behavior on settingsBg { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color settingsSidebarBg: isLightPalette
        ? mix(settingsBg, Qt.color("#e4e7f0"), 0.45)
        : mix(settingsBg, Qt.color("#000000"), 0.22)
    Behavior on settingsSidebarBg { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color settingsCardBg: isLightPalette
        ? withAlpha(Qt.color("#ffffff"), 0.72)
        : withAlpha(mix(rawBg, Qt.color("#ffffff"), 0.08), 0.75)
    Behavior on settingsCardBg { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color settingsCardBorder: withAlpha(textPrimary, isLightPalette ? 0.10 : 0.11)
    Behavior on settingsCardBorder { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color controlBg: withAlpha(textPrimary, isLightPalette ? 0.08 : 0.09)
    Behavior on controlBg { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color controlHover: withAlpha(textPrimary, isLightPalette ? 0.14 : 0.15)
    Behavior on controlHover { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    property color fallbackTileBg: withAlpha(textPrimary, isLightPalette ? 0.12 : 0.14)
    Behavior on fallbackTileBg { ColorAnimation { duration: root.transitionMs; easing.type: Easing.InOutCubic } }

    // Typography
    readonly property string fontFamily: "Inter"

    // -------------------------------------------------------------------------
    // Pywal JSON loader & live watcher
    // -------------------------------------------------------------------------
    function parseWalJson(raw) {
        if (!raw || raw.trim().length === 0)
            return;
        try {
            const parsed = JSON.parse(raw);
            const sp = parsed.special || {};
            const col = parsed.colors || {};
            if (sp.background) root.walBackground = safeColor(sp.background, "#161821");
            if (sp.foreground) root.walForeground = safeColor(sp.foreground, "#eef1f8");
            if (col.color1) root.walColor1 = safeColor(col.color1, "#f7768e");
            if (col.color2) root.walColor2 = safeColor(col.color2, "#9ece6a");
            if (col.color3) root.walColor3 = safeColor(col.color3, "#e0af68");
            if (col.color4) root.walColor4 = safeColor(col.color4, "#7aa2f7");
            if (col.color5) root.walColor5 = safeColor(col.color5, "#bb9af7");
            if (col.color6) root.walColor6 = safeColor(col.color6, "#7dcfff");
            if (col.color8) root.walColor8 = safeColor(col.color8, "#565f89");

            if (typeof parsed.wallpaper === "string") {
                root.wallpaperPath = parsed.wallpaper;
                const parts = parsed.wallpaper.split("/");
                root.wallpaperName = parts.length > 0 ? parts[parts.length - 1] : "";
            }
            root.pywalAvailable = true;
        } catch (e) {
            // Ignore partial writes while pywal is rewriting colors.json
        }
    }

    function reloadPywal() {
        walFile.reload();
    }

    // Brief retry in case pywal replaces the file atomically (unlink + rename)
    Timer {
        id: walRetryTimer
        interval: 120
        repeat: false
        onTriggered: {
            const p = root.walPath;
            walFile.path = "";
            walFile.path = p;
        }
    }

    FileView {
        id: walFile
        path: root.walPath
        preload: true
        watchChanges: true
        printErrors: false

        onLoaded: root.parseWalJson(walFile.text())
        onFileChanged: {
            walFile.reload();
            // Re-arm watch in case pywal replaced the inode atomically
            walRetryTimer.restart();
        }
        onLoadFailed: error => {
            root.pywalAvailable = false;
        }
    }
}
