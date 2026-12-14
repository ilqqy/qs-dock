pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    // Emitted when an app is launched so DockIcon can trigger the launch bounce
    signal appLaunching(string key)

    // Reactive outputs
    property var allDesktopApps: []
    property var dockItems: []
    property var _itemsByKey: ({})
    property int windowRevision: 0

    // macOS-style Downloads Stack & Trash state (event/on-demand refreshed, zero polling)
    property var downloadsList: []
    property int downloadsTotalCount: 0
    property int trashCount: 0
    property string trashSizeText: ""
    property bool trashBusy: false

    // Authoritative Hyprland state (clients + monitors) fetched strictly on Hyprland events
    // (zero polling, immune to Quickshell 0.3.2 <-> Hyprland 0.57 IPC schema changes)
    property var _liveClients: []
    property var _liveMonitors: []
    property bool _clientsSocketLoaded: false
    property bool _clientsQueryPending: false

    function itemByKey(key) {
        return root._itemsByKey[key] || null;
    }

    // Internal lookup indexes for O(1) DesktopEntry resolution
    property var _byId: ({})
    property var _byClass: ({})
    property var _byToken: ({})
    property var _byExec: ({})
    property var _webApps: []
    property var _lastFocusedByApp: ({})

    function extractWebAppToken(entry) {
        if (!entry) return "";
        const sources = [];
        if (entry.command && entry.command.length > 0) {
            for (let i = 0; i < entry.command.length; i++)
                sources.push(String(entry.command[i] || ""));
        } else if (entry.execString) {
            sources.push(String(entry.execString));
        }
        for (let i = 0; i < sources.length; i++) {
            const m = sources[i].match(/https?:\/\/[^?#\s"']+/i);
            if (!m) continue;
            let url = m[0].replace(/^https?:\/\//i, "").replace(/\/$/, "");
            try { url = decodeURIComponent(url); } catch (e) {}
            const tok = url.toLowerCase().replace(/[^a-z0-9]/g, "");
            if (tok.length >= 6) return tok;
        }
        return "";
    }

    // -------------------------------------------------------------------------
    // Normalization & Matching Helpers
    // -------------------------------------------------------------------------
    function normalizeToken(str) {
        if (!str) return "";
        let s = String(str).trim().toLowerCase();
        s = s.replace(/\.desktop$/, "");
        // Strip common reverse-DNS prefixes for secondary token matching
        return s.replace(/[^a-z0-9]/g, "");
    }

    function stripReverseDns(str) {
        if (!str) return "";
        const s = String(str).trim().toLowerCase().replace(/\.(desktop|app)$/, "");
        const parts = s.split(".");
        return parts.length > 0 ? parts[parts.length - 1] : s;
    }

    function execBasename(entry) {
        if (!entry) return "";
        let cmd = "";
        if (entry.command && entry.command.length > 0) {
            cmd = String(entry.command[0] || "");
            // Handle flatpak run <app-id>
            if (cmd.endsWith("flatpak") && entry.command.length >= 3) {
                for (let i = 1; i < entry.command.length; i++) {
                    const arg = String(entry.command[i] || "");
                    if (arg !== "run" && !arg.startsWith("-") && arg.indexOf(".") >= 0) {
                        return arg.toLowerCase();
                    }
                }
            }
        } else if (entry.execString) {
            cmd = String(entry.execString).trim().split(/\s+/)[0] || "";
        }
        if (!cmd) return "";
        const slash = cmd.lastIndexOf("/");
        let base = slash >= 0 ? cmd.substring(slash + 1) : cmd;
        base = base.replace(/^(\.|-)+/, "").replace(/-wrapped$/, "");
        return base.toLowerCase();
    }

    function detectSource(entry) {
        if (!entry) return "XDG";
        const execStr = String(entry.execString || "");
        const idStr = String(entry.id || "");
        if (execStr.indexOf("flatpak") >= 0 || idStr.indexOf("flatpak") >= 0)
            return "Flatpak";
        if (execStr.indexOf("/nix/store/") >= 0)
            return "Nix";
        return "XDG";
    }

    function iconSourceFor(iconName) {
        if (!iconName || String(iconName).trim().length === 0)
            return "";
        const name = String(iconName).trim();
        if (name.startsWith("file://") || name.startsWith("image://"))
            return name;
        if (name.startsWith("/"))
            return "file://" + name;
        const resolved = Quickshell.iconPath(name, true);
        if (resolved && resolved.length > 0)
            return resolved;
        return "";
    }

    // -------------------------------------------------------------------------
    // DesktopEntries Indexing
    // -------------------------------------------------------------------------
    function rebuildDesktopIndex() {
        const list = DesktopEntries.applications ? DesktopEntries.applications.values : [];
        const byId = {};
        const byClass = {};
        const byToken = {};
        const byExec = {};
        const webApps = [];
        const visibleApps = [];

        for (let i = 0; i < list.length; i++) {
            const entry = list[i];
            if (!entry || !entry.id)
                continue;

            const idLower = String(entry.id).toLowerCase();
            const idNoExt = idLower.replace(/\.desktop$/, "");
            byId[idLower] = entry;
            byId[idNoExt] = entry;

            if (entry.startupClass && entry.startupClass.length > 0) {
                const sc = String(entry.startupClass).toLowerCase();
                if (!byClass[sc]) byClass[sc] = entry;
                const scTok = normalizeToken(sc);
                if (scTok && !byToken[scTok]) byToken[scTok] = entry;
            }

            const lastSeg = stripReverseDns(idNoExt);
            if (lastSeg && !byClass[lastSeg])
                byClass[lastSeg] = entry;

            const idTok = normalizeToken(idNoExt);
            if (idTok && !byToken[idTok])
                byToken[idTok] = entry;

            const segTok = normalizeToken(lastSeg);
            if (segTok && !byToken[segTok])
                byToken[segTok] = entry;

            const nameTok = normalizeToken(entry.name);
            if (nameTok && !byToken[nameTok])
                byToken[nameTok] = entry;

            const exe = execBasename(entry);
            if (exe) {
                if (!byExec[exe]) byExec[exe] = entry;
                const exeTok = normalizeToken(exe);
                if (exeTok && !byToken[exeTok]) byToken[exeTok] = entry;
            }

            // Index Steam game desktop entries (`Exec=steam steam://rungameid/<id>`)
            // so Hyprland `steam_app_<id>` windows resolve to the game's real icon & name
            const steamExecMatch = /steam:\/\/rungameid\/(\d+)/i.exec(String(entry.execString || ""));
            if (steamExecMatch) {
                const steamCls = "steam_app_" + steamExecMatch[1];
                byClass[steamCls] = entry;
            }

            // Index web-app / PWA desktop entries by normalized URL token
            const webTok = extractWebAppToken(entry);
            if (webTok.length >= 6) {
                webApps.push({ token: webTok, entry: entry });
            }

            if (!entry.noDisplay) {
                visibleApps.push({
                    id: String(entry.id),
                    name: String(entry.name || entry.id),
                    genericName: String(entry.genericName || ""),
                    comment: String(entry.comment || ""),
                    icon: String(entry.icon || ""),
                    categories: entry.categories ? Array.from(entry.categories) : [],
                    keywords: entry.keywords ? Array.from(entry.keywords) : [],
                    source: detectSource(entry),
                    entry: entry
                });
            }
        }

        visibleApps.sort((a, b) => a.name.localeCompare(b.name));

        root._byId = byId;
        root._byClass = byClass;
        root._byToken = byToken;
        root._byExec = byExec;
        root._webApps = webApps;
        root.allDesktopApps = visibleApps;

        maybePopulateDefaultPins();
        rebuildDockModel();
    }

    function findDesktopEntry(idOrClass) {
        if (!idOrClass) return null;
        const raw = String(idOrClass).trim();
        if (raw.length === 0) return null;
        const lower = raw.toLowerCase();
        const noExt = lower.replace(/\.desktop$/, "");

        if (root._byId[lower]) return root._byId[lower];
        if (root._byId[noExt]) return root._byId[noExt];

        const direct = DesktopEntries.byId(raw) || DesktopEntries.byId(noExt);
        if (direct) return direct;

        if (root._byClass[lower]) return root._byClass[lower];
        if (root._byClass[noExt]) return root._byClass[noExt];

        const seg = stripReverseDns(noExt);
        if (seg && root._byClass[seg]) return root._byClass[seg];

        if (root._byExec[lower]) return root._byExec[lower];
        if (seg && root._byExec[seg]) return root._byExec[seg];

        const heuristic = DesktopEntries.heuristicLookup(raw);
        if (heuristic) return heuristic;

        const tok = normalizeToken(noExt);
        if (tok && root._byToken[tok]) return root._byToken[tok];

        const segTok = normalizeToken(seg);
        if (segTok && root._byToken[segTok]) return root._byToken[segTok];

        // Match Chromium / browser PWA windows (e.g. chrome-chatgpt.com__-Default)
        if (tok && tok.length >= 6 && root._webApps && root._webApps.length > 0) {
            for (let i = 0; i < root._webApps.length; i++) {
                if (tok.indexOf(root._webApps[i].token) >= 0)
                    return root._webApps[i].entry;
            }
        }

        return null;
    }

    function maybePopulateDefaultPins() {
        if (!ConfigService.loaded || !ConfigService.needsDefaultPins)
            return;
        if (root.allDesktopApps.length === 0)
            return;

        const preferred = [
            ["zen-beta", "zen", "firefox", "chromium", "google-chrome", "brave-browser"],
            ["kitty", "alacritty", "foot", "wezterm", "org.gnome.Terminal"],
            ["org.gnome.Nautilus", "nautilus", "thunar", "dolphin", "nemo"],
            ["com.ayugram.desktop", "org.telegram.desktop", "vesktop", "discord"],
            ["spotifast", "spotify"],
            ["code", "codium", "org.kde.kate", "nvim"],
            ["steam"]
        ];

        const chosen = [];
        const seen = {};
        for (let g = 0; g < preferred.length; g++) {
            const group = preferred[g];
            for (let c = 0; c < group.length; c++) {
                const entry = findDesktopEntry(group[c]);
                if (entry && !seen[entry.id]) {
                    seen[entry.id] = true;
                    chosen.push({ type: "desktop", id: String(entry.id) });
                    break;
                }
            }
        }

        // Fill with first few installed apps if none of the defaults matched
        for (let i = 0; i < root.allDesktopApps.length && chosen.length < 5; i++) {
            const a = root.allDesktopApps[i];
            if (!seen[a.id]) {
                seen[a.id] = true;
                chosen.push({ type: "desktop", id: a.id });
            }
        }

        ConfigService.setInitialDefaultPins(chosen);
    }

    // -------------------------------------------------------------------------
    // Hyprland Window Matching (Authoritative via native Hyprland IPC socket)
    // -------------------------------------------------------------------------
    function normalizeClientObject(ipc) {
        if (!ipc || typeof ipc !== "object")
            return null;

        // Strictly require mapped, non-hidden, real-sized, classed windows
        // (eliminates invisible 1x1 XWayland/Steam/SDL "Input" helper windows)
        if (ipc.mapped !== true || ipc.hidden === true)
            return null;

        const size = Array.isArray(ipc.size) ? ipc.size : [0, 0];
        if (size[0] <= 1 || size[1] <= 1)
            return null;

        const cls = String(ipc.class || "").trim();
        const initCls = String(ipc.initialClass || "").trim();
        if (cls.length === 0 && initCls.length === 0)
            return null;

        const addr = String(ipc.address || "");
        if (addr.length === 0)
            return null;

        const wsObj = ipc.workspace || {};
        const wsName = String(wsObj.name || "");
        const wsId = (wsObj.id !== undefined) ? Number(wsObj.id) : -999;
        // Skip unmapped/invalid workspace -1 if not a special workspace
        if (wsId === -1 && !wsName.startsWith("special"))
            return null;

        const title = String(ipc.title || cls || initCls || "Window");
        const monId = (ipc.monitor !== undefined) ? Number(ipc.monitor) : -1;
        const activeAddr = Hyprland.activeToplevel ? String(Hyprland.activeToplevel.address || "") : "";
        const normAddr = addr.startsWith("0x") ? addr : ("0x" + addr);
        const normActive = activeAddr.length > 0
            ? (activeAddr.startsWith("0x") ? activeAddr : ("0x" + activeAddr))
            : "";
        const active = normActive.length > 0 && normAddr.toLowerCase() === normActive.toLowerCase();
        const focusHistory = (ipc.focusHistoryID !== undefined) ? Number(ipc.focusHistoryID) : 9999;

        return {
            address: normAddr,
            rawAddress: addr,
            winClass: cls,
            initialClass: initCls,
            title: title,
            workspaceId: wsId,
            workspaceName: wsName,
            monitorId: monId,
            active: active,
            urgent: false,
            focusHistoryID: focusHistory,
            floating: Boolean(ipc.floating),
            fullscreen: Number(ipc.fullscreen || 0),
            visible: ipc.visible !== undefined ? Boolean(ipc.visible) : true,
            hidden: Boolean(ipc.hidden),
            at: Array.isArray(ipc.at) ? ipc.at : [0, 0],
            size: size
        };
    }

    function extractWindowInfo(tl) {
        if (!tl) return null;
        // Require a live Wayland toplevel handle + populated IPC object to avoid stale ghosts
        if (!tl.wayland) return null;
        const ipc = tl.lastIpcObject;
        if (!ipc || Object.keys(ipc).length === 0)
            return null;
        const info = normalizeClientObject(ipc);
        if (!info) return null;
        info.active = Boolean(tl.activated || info.active);
        info.urgent = Boolean(tl.urgent);
        return info;
    }

    function currentWindowsList() {
        const out = [];
        if (root._clientsSocketLoaded) {
            const raw = root._liveClients || [];
            // Build urgent/active lookup from Hyprland.toplevels if present
            const urgentByAddr = {};
            const tls = Hyprland.toplevels ? Hyprland.toplevels.values : [];
            for (let i = 0; i < tls.length; i++) {
                const t = tls[i];
                if (t && t.address && t.urgent) {
                    const a = String(t.address);
                    urgentByAddr[(a.startsWith("0x") ? a : ("0x" + a)).toLowerCase()] = true;
                }
            }
            for (let i = 0; i < raw.length; i++) {
                const info = normalizeClientObject(raw[i]);
                if (!info) continue;
                if (urgentByAddr[info.address.toLowerCase()])
                    info.urgent = true;
                out.push(info);
            }
            return out;
        }

        // Initial fallback before first socket response arrives
        const tls = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        for (let i = 0; i < tls.length; i++) {
            const info = extractWindowInfo(tls[i]);
            if (info) out.push(info);
        }
        return out;
    }

    function requestClientsFromHyprland() {
        if (clientsProc.running) {
            root._clientsQueryPending = true;
            return;
        }
        root._clientsQueryPending = false;
        clientsProc.running = true;
    }

    function matchWindowToCustom(win, customList) {
        const clsLower = win.winClass.toLowerCase();
        const initLower = win.initialClass.toLowerCase();
        const clsTok = normalizeToken(clsLower);
        for (let i = 0; i < customList.length; i++) {
            const c = customList[i];
            const wm = String(c.wmClass || "").trim().toLowerCase();
            if (wm.length > 0 && (clsLower === wm || initLower === wm || normalizeToken(wm) === clsTok)) {
                return c;
            }
            const cmdBase = String(c.exec || "").trim().split(/\s+/)[0] || "";
            const slash = cmdBase.lastIndexOf("/");
            const exe = (slash >= 0 ? cmdBase.substring(slash + 1) : cmdBase).toLowerCase();
            if (exe.length > 0 && (clsLower === exe || initLower === exe)) {
                return c;
            }
        }
        return null;
    }

    function matchWindowToDesktop(win) {
        let entry = null;
        if (win.winClass) entry = findDesktopEntry(win.winClass);
        if (!entry && win.initialClass) entry = findDesktopEntry(win.initialClass);
        if (!entry && win.winClass) {
            // Try stripping suffixes like "-bin", "-beta", ".exe"
            const cleaned = win.winClass.toLowerCase().replace(/(\.exe|-bin|-wrapped)$/, "");
            if (cleaned !== win.winClass.toLowerCase())
                entry = findDesktopEntry(cleaned);
        }
        return entry;
    }

    // -------------------------------------------------------------------------
    // Dock Model Builder
    // -------------------------------------------------------------------------
    function rebuildDockModel() {
        const pinned = ConfigService.pinnedApps || [];
        const customEntries = pinned.filter(p => p && p.type === "custom");

        // Gather all real mapped Hyprland windows (authoritative socket list)
        const allWindows = currentWindowsList();
        const windowsByKey = {};
        const unpinnedBuckets = {};
        const unpinnedOrder = [];

        // Map pinned keys for quick lookup
        const pinnedKeyMap = {};
        for (let i = 0; i < pinned.length; i++) {
            const p = pinned[i];
            if (!p || !p.id) continue;
            if (p.type === "custom") {
                pinnedKeyMap["custom:" + p.id] = p;
            } else {
                const de = findDesktopEntry(p.id);
                const canonicalId = de ? String(de.id) : String(p.id);
                pinnedKeyMap["desktop:" + canonicalId.toLowerCase()] = {
                    key: "desktop:" + canonicalId.toLowerCase(),
                    pinnedIndex: i,
                    entry: de,
                    id: canonicalId
                };
            }
        }

        for (let i = 0; i < allWindows.length; i++) {
            const win = allWindows[i];
            if (!win) continue;
            // Skip our own dock/settings windows
            const lc = win.winClass.toLowerCase();
            if (lc === "org.quickshell" && win.title.indexOf("QS Dock") >= 0)
                continue;

            let bucketKey = "";
            let matchedDesktop = null;

            const customMatch = matchWindowToCustom(win, customEntries);
            if (customMatch) {
                bucketKey = "custom:" + customMatch.id;
            } else {
                matchedDesktop = matchWindowToDesktop(win);
                if (matchedDesktop) {
                    bucketKey = "desktop:" + String(matchedDesktop.id).toLowerCase();
                } else {
                    const fallbackId = (win.winClass || win.initialClass || win.title || "window").toLowerCase();
                    bucketKey = "running:" + fallbackId;
                }
            }

            if (!windowsByKey[bucketKey])
                windowsByKey[bucketKey] = [];
            windowsByKey[bucketKey].push(win);

            if (!pinnedKeyMap[bucketKey] && !unpinnedBuckets[bucketKey]) {
                unpinnedBuckets[bucketKey] = {
                    key: bucketKey,
                    desktopEntry: matchedDesktop,
                    fallbackClass: win.winClass || win.initialClass || win.title
                };
                unpinnedOrder.push(bucketKey);
            }
        }

        // Sort each bucket's windows by focusHistoryID (most recently focused first)
        for (const k in windowsByKey) {
            windowsByKey[k].sort((a, b) => a.focusHistoryID - b.focusHistoryID);
        }

        const items = [];

        // 1. Pinned apps (in exact configured order)
        for (let i = 0; i < pinned.length; i++) {
            const p = pinned[i];
            if (!p || !p.id) continue;

            if (p.type === "custom") {
                const key = "custom:" + p.id;
                const wins = windowsByKey[key] || [];
                items.push({
                    key: key,
                    type: "custom",
                    appId: p.id,
                    pinnedIndex: i,
                    pinned: true,
                    name: p.name || p.exec || "App",
                    icon: p.icon || "",
                    exec: p.exec || "",
                    wmClass: p.wmClass || "",
                    desktopEntry: null,
                    windows: wins,
                    windowCount: wins.length,
                    isRunning: wins.length > 0,
                    isActive: wins.some(w => w.active),
                    isUrgent: wins.some(w => w.urgent)
                });
            } else {
                const de = findDesktopEntry(p.id);
                const canonicalId = de ? String(de.id) : String(p.id);
                const key = "desktop:" + canonicalId.toLowerCase();
                const wins = windowsByKey[key] || [];
                items.push({
                    key: key,
                    type: "desktop",
                    appId: canonicalId,
                    pinnedIndex: i,
                    pinned: true,
                    name: de ? String(de.name || canonicalId) : String(p.id),
                    icon: de ? String(de.icon || "") : "",
                    exec: de ? String(de.execString || "") : "",
                    wmClass: de ? String(de.startupClass || "") : "",
                    desktopEntry: de,
                    windows: wins,
                    windowCount: wins.length,
                    isRunning: wins.length > 0,
                    isActive: wins.some(w => w.active),
                    isUrgent: wins.some(w => w.urgent)
                });
            }
        }

        // 2. Unpinned running apps (optional)
        const allowUnpinned = !ConfigService.showOnlyPinned && ConfigService.showRunningUnpinned;
        if (allowUnpinned && unpinnedOrder.length > 0) {
            if (items.length > 0 && ConfigService.showSeparator) {
                items.push({
                    key: "__separator__",
                    type: "separator",
                    appId: "",
                    pinnedIndex: -1,
                    pinned: false,
                    name: "",
                    icon: "",
                    exec: "",
                    wmClass: "",
                    desktopEntry: null,
                    windows: [],
                    windowCount: 0,
                    isRunning: false,
                    isActive: false,
                    isUrgent: false
                });
            }

            for (let i = 0; i < unpinnedOrder.length; i++) {
                const key = unpinnedOrder[i];
                const meta = unpinnedBuckets[key];
                const wins = windowsByKey[key] || [];
                const de = meta.desktopEntry;
                const firstWin = wins.length > 0 ? wins[0] : null;
                const clsRaw = meta.fallbackClass || "";
                const steamMatch = /^steam_app_(\d+)$/i.exec(clsRaw);

                let displayName = "";
                let iconVal = "";
                if (de) {
                    displayName = String(de.name || de.id);
                    iconVal = String(de.icon || "");
                } else if (steamMatch) {
                    const winTitle = firstWin ? String(firstWin.title || "").trim() : "";
                    displayName = winTitle.length > 0 ? winTitle : ("Steam App " + steamMatch[1]);
                    const steamIcon = "steam_icon_" + steamMatch[1];
                    iconVal = Quickshell.iconPath(steamIcon, true) ? steamIcon : "steam";
                } else {
                    const seg = stripReverseDns(clsRaw);
                    const winTitle = firstWin ? String(firstWin.title || "").trim() : "";
                    const prettySeg = seg.length > 0 ? (seg.charAt(0).toUpperCase() + seg.slice(1)) : "";
                    displayName = prettySeg.length > 0 ? prettySeg : (winTitle.length > 0 ? winTitle : "Application");
                    iconVal = Quickshell.iconPath(clsRaw.toLowerCase(), true)
                        ? clsRaw.toLowerCase()
                        : (Quickshell.iconPath(seg, true) ? seg : clsRaw.toLowerCase());
                }

                items.push({
                    key: key,
                    type: de ? "desktop" : "running",
                    appId: de ? String(de.id) : meta.fallbackClass,
                    pinnedIndex: -1,
                    pinned: false,
                    name: displayName,
                    icon: iconVal,
                    exec: de ? String(de.execString || "") : "",
                    wmClass: meta.fallbackClass,
                    desktopEntry: de,
                    windows: wins,
                    windowCount: wins.length,
                    isRunning: true,
                    isActive: wins.some(w => w.active),
                    isUrgent: wins.some(w => w.urgent)
                });
            }
        }

        // 3. macOS-style right utility stack: Downloads & Trash
        if (ConfigService.showDownloads || ConfigService.showTrash) {
            if (items.length > 0) {
                items.push({
                    key: "__util_separator__",
                    type: "separator",
                    appId: "",
                    pinnedIndex: -1,
                    pinned: false,
                    name: "",
                    icon: "",
                    exec: "",
                    wmClass: "",
                    desktopEntry: null,
                    windows: [],
                    windowCount: 0,
                    isRunning: false,
                    isActive: false,
                    isUrgent: false
                });
            }

            if (ConfigService.showDownloads) {
                items.push({
                    key: "__downloads__",
                    type: "downloads",
                    appId: "__downloads__",
                    pinnedIndex: -1,
                    pinned: false,
                    name: "Загрузки",
                    icon: "folder-download",
                    exec: "",
                    wmClass: "",
                    desktopEntry: null,
                    windows: [],
                    windowCount: 0,
                    isRunning: false,
                    isActive: false,
                    isUrgent: false
                });
            }

            if (ConfigService.showTrash) {
                items.push({
                    key: "__trash__",
                    type: "trash",
                    appId: "__trash__",
                    pinnedIndex: -1,
                    pinned: false,
                    name: root.trashCount > 0 ? ("Корзина (" + root.trashCount + ")") : "Корзина",
                    icon: root.trashCount > 0 ? "user-trash-full" : "user-trash",
                    exec: "",
                    wmClass: "",
                    desktopEntry: null,
                    windows: [],
                    windowCount: 0,
                    isRunning: false,
                    isActive: false,
                    isUrgent: false
                });
            }
        }

        const byKey = {};
        for (let i = 0; i < items.length; i++) {
            byKey[items[i].key] = items[i];
        }
        root._itemsByKey = byKey;
        root.dockItems = items;
    }

    // -------------------------------------------------------------------------
    // Launch, Focus, Cycle & Window Actions
    // -------------------------------------------------------------------------
    function launchApp(item) {
        if (!item || item.type === "separator")
            return;

        root.appLaunching(item.key);

        if (item.type === "custom" && item.exec && item.exec.length > 0) {
            Quickshell.execDetached(["sh", "-c", item.exec]);
            return;
        }

        const de = item.desktopEntry || findDesktopEntry(item.appId);
        if (de) {
            if (de.runInTerminal) {
                const term = Quickshell.env("TERMINAL") || "kitty";
                const cmd = (de.command && de.command.length > 0) ? de.command : ["sh", "-c", de.execString];
                Quickshell.execDetached([term, "-e"].concat(Array.from(cmd)));
            } else {
                de.execute();
            }
            return;
        }

        if (item.exec && item.exec.length > 0) {
            Quickshell.execDetached(["sh", "-c", item.exec]);
        }
    }

    function focusWindow(address) {
        if (!address) return;
        const addr = String(address).startsWith("0x") ? String(address) : ("0x" + String(address));
        if (Hyprland.usingLua) {
            Hyprland.dispatch("hl.dsp.focus({ window = \"address:" + addr + "\" })");
        } else {
            Hyprland.dispatch("focuswindow address:" + addr);
        }
    }

    function closeWindow(address) {
        if (!address) return;
        const addr = String(address).startsWith("0x") ? String(address) : ("0x" + String(address));
        if (Hyprland.usingLua) {
            Hyprland.dispatch("hl.dsp.window.close({ window = \"address:" + addr + "\" })");
        } else {
            Hyprland.dispatch("closewindow address:" + addr);
        }
    }

    function closeAllWindows(item) {
        if (!item || !item.windows) return;
        for (let i = 0; i < item.windows.length; i++) {
            closeWindow(item.windows[i].address);
        }
    }

    function activateOrLaunch(item) {
        if (!item || item.type === "separator")
            return;

        if (ConfigService.clickAction === "launch") {
            launchApp(item);
            return;
        }

        const wins = item.windows || [];
        if (wins.length === 0) {
            launchApp(item);
            return;
        }

        if (wins.length === 1) {
            focusWindow(wins[0].address);
            return;
        }

        // Multiple windows: if one is already active, cycle to the next window in stable address order
        const sorted = wins.slice().sort((a, b) => a.address.localeCompare(b.address));
        let activeIdx = -1;
        for (let i = 0; i < sorted.length; i++) {
            if (sorted[i].active) {
                activeIdx = i;
                break;
            }
        }

        if (activeIdx >= 0) {
            const nextWin = sorted[(activeIdx + 1) % sorted.length];
            focusWindow(nextWin.address);
        } else {
            // Focus the most recently focused window of this app
            focusWindow(wins[0].address);
        }
    }

    function togglePin(item) {
        if (!item || item.type === "separator")
            return;
        if (item.pinned) {
            ConfigService.unpinById(item.appId);
        } else if (item.desktopEntry) {
            ConfigService.pinDesktopApp(item.desktopEntry.id);
        } else if (item.appId) {
            // Pin unmapped running app as a custom entry so user can still pin anything!
            ConfigService.addCustomApp(item.name, item.wmClass || item.appId, item.icon, item.wmClass || item.appId);
        }
    }

    // -------------------------------------------------------------------------
    // Monitor, Fullscreen & Smart-Hide Overlap Queries (Event-Driven)
    // -------------------------------------------------------------------------
    function liveMonitorByName(screenName) {
        const mons = root._liveMonitors || [];
        for (let i = 0; i < mons.length; i++) {
            if (mons[i] && mons[i].name === screenName)
                return mons[i];
        }
        // Fallback to Quickshell Hyprland.monitors before first IPC response
        const qmons = Hyprland.monitors ? Hyprland.monitors.values : [];
        for (let i = 0; i < qmons.length; i++) {
            const m = qmons[i];
            if (m && m.name === screenName) {
                return {
                    id: m.id,
                    name: m.name,
                    x: m.x,
                    y: m.y,
                    width: m.width,
                    height: m.height,
                    scale: m.scale,
                    transform: (m.lastIpcObject && m.lastIpcObject.transform) ? Number(m.lastIpcObject.transform) : 0,
                    activeWorkspace: m.activeWorkspace ? { id: m.activeWorkspace.id, name: m.activeWorkspace.name } : null,
                    specialWorkspace: { id: 0, name: "" }
                };
            }
        }
        return null;
    }

    function hasFullscreenOnMonitor(screenName) {
        const _rev = root.windowRevision;
        const mon = liveMonitorByName(screenName);
        if (!mon || !mon.activeWorkspace)
            return false;

        const activeWsId = Number(mon.activeWorkspace.id);
        const wins = currentWindowsList();
        for (let i = 0; i < wins.length; i++) {
            const info = wins[i];
            if (!info || !info.visible || info.hidden) continue;
            if (info.monitorId === Number(mon.id) && info.workspaceId === activeWsId && info.fullscreen > 0)
                return true;
        }
        return false;
    }

    function hasWindowsOnActiveWorkspace(screenName) {
        const _rev = root.windowRevision;
        const mon = liveMonitorByName(screenName);
        if (!mon || !mon.activeWorkspace)
            return false;

        const monId = Number(mon.id);
        const activeWsId = Number(mon.activeWorkspace.id);
        const specialName = (mon.specialWorkspace && mon.specialWorkspace.name)
            ? String(mon.specialWorkspace.name)
            : "";

        const wins = currentWindowsList();
        for (let i = 0; i < wins.length; i++) {
            const info = wins[i];
            if (!info || info.hidden) continue;
            if (info.monitorId !== monId) continue;
            // Ignore our own QS Dock Settings window
            if (info.winClass.toLowerCase() === "org.quickshell" && info.title.indexOf("QS Dock") >= 0)
                continue;
            const onActiveWs = info.workspaceId === activeWsId;
            const onOpenSpecial = specialName.length > 0 && info.workspaceName === specialName;
            if (onActiveWs || onOpenSpecial)
                return true;
        }
        return false;
    }

    function hasWindowOverlap(screenName, dockWidth, dockHeight, bottomMargin) {
        const _rev = root.windowRevision;
        const mon = liveMonitorByName(screenName);
        if (!mon || !mon.activeWorkspace)
            return false;

        const scale = (mon.scale && mon.scale > 0) ? Number(mon.scale) : 1.0;
        const transform = Number(mon.transform || 0);
        const rotated = (transform === 1 || transform === 3 || transform === 5 || transform === 7);
        const logicalW = (rotated ? Number(mon.height) : Number(mon.width)) / scale;
        const logicalH = (rotated ? Number(mon.width) : Number(mon.height)) / scale;

        const dockLeft = Number(mon.x) + (logicalW - dockWidth) / 2;
        const dockRight = dockLeft + dockWidth;
        const dockBottom = Number(mon.y) + logicalH - bottomMargin;
        const dockTop = dockBottom - dockHeight;

        const monId = Number(mon.id);
        const activeWsId = Number(mon.activeWorkspace.id);
        const specialName = (mon.specialWorkspace && mon.specialWorkspace.name)
            ? String(mon.specialWorkspace.name)
            : "";
        const wins = currentWindowsList();

        for (let i = 0; i < wins.length; i++) {
            const info = wins[i];
            if (!info || !info.visible || info.hidden) continue;
            if (info.monitorId !== monId) continue;
            const onActiveWs = info.workspaceId === activeWsId;
            const onOpenSpecial = specialName.length > 0 && info.workspaceName === specialName;
            if (!onActiveWs && !onOpenSpecial) continue;

            const wx = info.at[0];
            const wy = info.at[1];
            const ww = info.size[0];
            const wh = info.size[1];
            if (ww <= 0 || wh <= 0) continue;

            const overlapsX = wx < dockRight && (wx + ww) > dockLeft;
            const overlapsY = wy < dockBottom && (wy + wh) > dockTop;
            if (overlapsX && overlapsY)
                return true;
        }
        return false;
    }

    // -------------------------------------------------------------------------
    // Authoritative Hyprland State Sync (Event-Driven ONLY — Zero Polling!)
    // Runs only on window/workspace/monitor events (never on hover/idle).
    // -------------------------------------------------------------------------
    Process {
        id: clientsProc
        command: ["sh", "-c", "printf '{\"clients\":%s,\"monitors\":%s}' \"$(hyprctl -j clients)\" \"$(hyprctl -j monitors)\""]

        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text);
                    if (parsed && Array.isArray(parsed.clients)) {
                        root._liveClients = parsed.clients;
                        root._clientsSocketLoaded = true;
                    }
                    if (parsed && Array.isArray(parsed.monitors)) {
                        root._liveMonitors = parsed.monitors;
                    }
                    root.windowRevision += 1;
                    root.rebuildDockModel();
                } catch (e) {
                    // Ignore transient parse issue
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (root._clientsQueryPending) {
                root._clientsQueryPending = false;
                root.requestClientsFromHyprland();
            }
        }
    }

    // -------------------------------------------------------------------------
    // Downloads Stack & Trash Helpers (on-demand, zero continuous polling)
    // -------------------------------------------------------------------------
    function formatBytes(bytes) {
        const b = Number(bytes || 0);
        if (b < 1024) return b + " Б";
        if (b < 1024 * 1024) return (b / 1024).toFixed(1) + " КБ";
        if (b < 1024 * 1024 * 1024) return (b / (1024 * 1024)).toFixed(1) + " МБ";
        return (b / (1024 * 1024 * 1024)).toFixed(2) + " ГБ";
    }

    function iconNameForFile(name, isDir) {
        if (isDir) return "folder";
        const lower = String(name || "").toLowerCase();
        const dot = lower.lastIndexOf(".");
        const ext = dot >= 0 ? lower.substring(dot + 1) : "";
        if (["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg", "avif"].indexOf(ext) >= 0)
            return "image-x-generic";
        if (["mp4", "mkv", "webm", "mov", "avi"].indexOf(ext) >= 0)
            return "video-x-generic";
        if (["mp3", "flac", "ogg", "wav", "m4a", "opus"].indexOf(ext) >= 0)
            return "audio-x-generic";
        if (ext === "pdf")
            return "application-pdf";
        if (["zip", "tar", "gz", "xz", "zst", "7z", "rar", "bz2"].indexOf(ext) >= 0)
            return "package-x-generic";
        if (["appimage", "sh", "bin", "run", "exe", "deb", "rpm"].indexOf(ext) >= 0)
            return "application-x-executable";
        return "text-x-generic";
    }

    function isImageFile(name) {
        const lower = String(name || "").toLowerCase();
        const dot = lower.lastIndexOf(".");
        const ext = dot >= 0 ? lower.substring(dot + 1) : "";
        return ["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg"].indexOf(ext) >= 0;
    }

    function refreshDownloads() {
        if (!downloadsProc.running)
            downloadsProc.running = true;
    }

    function copyToDownloads(urls) {
        if (copyProc.running || !urls.length) return false;
        const paths = [];
        for (const url of urls) {
            const uri = String(url);
            if (!uri.startsWith("file:///")) return false;
            try {
                const path = decodeURIComponent(uri.slice(7));
                if (path.includes("\0")) return false;
                paths.push(path);
            } catch (e) {
                return false;
            }
        }
        // Pass paths as arguments, never interpolate them into the shell script.
        copyProc.command = ["sh", "-c",
            'for f do [ -f "$f" ] || exit 1; done; ' +
            'exec cp --update=none-fail --target-directory="$HOME/Downloads" -- "$@"',
            "qs-dock-copy"].concat(paths);
        copyProc.running = true;
        return true;
    }

    Process {
        id: copyProc
        onExited: (code, status) => {
            root.refreshDownloads();
            if (code !== 0 || status !== 0)
                Quickshell.execDetached(["notify-send", "Загрузки",
                    "Не все файлы скопированы. Проверьте имена и доступ к файлам."]);
        }
    }

    function refreshTrash() {
        if (!trashProc.running)
            trashProc.running = true;
    }

    function openFile(filePath) {
        if (!filePath) return;
        Quickshell.execDetached(["xdg-open", String(filePath)]);
    }

    function openDownloadsFolder() {
        Quickshell.execDetached(["xdg-open", ConfigService.homeDir + "/Downloads"]);
    }

    function openTrashFolder() {
        Quickshell.execDetached(["sh", "-c", "nautilus trash:/// 2>/dev/null || xdg-open trash:///"]);
    }

    function emptyTrash() {
        if (root.trashBusy) return;
        root.trashBusy = true;
        emptyTrashProc.running = true;
    }

    Process {
        id: downloadsProc
        command: [
            "sh", "-c",
            "dir=\"$HOME/Downloads\"; [ -d \"$dir\" ] || exit 0; " +
            "find \"$dir\" -mindepth 1 -maxdepth 1 -not -name '.*' -printf '%T@\\t%y\\t%s\\t%f\\0' 2>/dev/null " +
            "| sort -zrn"
        ]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                const lines = text.split("\0").filter(line => line.length > 0);
                const dir = ConfigService.homeDir + "/Downloads";
                const out = [];
                const maxItems = Math.min(lines.length, 16);
                for (let i = 0; i < maxItems; i++) {
                    const parts = lines[i].split("\t");
                    if (parts.length < 4) continue;
                    const ts = Number(parts[0]) || 0;
                    const isDir = parts[1] === "d";
                    const sizeBytes = Number(parts[2]) || 0;
                    const name = parts.slice(3).join("\t");
                    const fullPath = dir + "/" + name;
                    const dt = new Date(ts * 1000);
                    const dateStr = dt.toLocaleDateString(Qt.locale(), "dd MMM");
                    out.push({
                        name: name,
                        path: fullPath,
                        fileUrl: "file://" + fullPath.split("/").map(part => encodeURIComponent(part)).join("/"),
                        isDir: isDir,
                        sizeText: isDir ? "Папка" : root.formatBytes(sizeBytes),
                        dateText: dateStr,
                        isImage: !isDir && root.isImageFile(name),
                        iconName: root.iconNameForFile(name, isDir)
                    });
                }
                root.downloadsTotalCount = lines.length;
                root.downloadsList = out;
            }
        }
    }

    Process {
        id: trashProc
        command: [
            "sh", "-c",
            "t=\"${XDG_DATA_HOME:-$HOME/.local/share}/Trash/files\"; " +
            "if [ -d \"$t\" ]; then " +
            "  cnt=$(find \"$t\" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l); " +
            "  sz=$(du -sh \"$t\" 2>/dev/null | awk '{print $1}'); " +
            "  printf '%s\\t%s\\n' \"$cnt\" \"${sz:-0}\"; " +
            "else printf '0\\t0\\n'; fi"
        ]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                const parts = text.trim().split("\t");
                const nextCount = parts.length > 0 ? (parseInt(parts[0], 10) || 0) : 0;
                const nextSize = parts.length > 1 ? String(parts[1] || "") : "";
                const changed = (nextCount !== root.trashCount);
                root.trashCount = nextCount;
                root.trashSizeText = nextSize;
                if (changed)
                    root.rebuildDockModel();
            }
        }
    }

    Process {
        id: emptyTrashProc
        command: [
            "sh", "-c",
            "t=\"${XDG_DATA_HOME:-$HOME/.local/share}/Trash\"; " +
            "rm -rf \"$t/files\"/* \"$t/files\"/.[!.]* \"$t/info\"/* 2>/dev/null || true"
        ]
        onExited: (exitCode, exitStatus) => {
            root.trashBusy = false;
            root.refreshTrash();
        }
    }

    // -------------------------------------------------------------------------
    // Event-Driven Connections (Zero Polling!)
    // -------------------------------------------------------------------------
    Timer {
        id: hyprRefreshDebounce
        interval: 45
        repeat: false
        onTriggered: {
            Hyprland.refreshWorkspaces();
            root.requestClientsFromHyprland();
        }
    }

    Timer {
        id: dockRebuildDebounce
        interval: 25
        repeat: false
        onTriggered: {
            root.windowRevision += 1;
            root.rebuildDockModel();
        }
    }

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            root.rebuildDesktopIndex();
        }
    }

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() {
            root.rebuildDesktopIndex();
        }
    }

    Connections {
        target: ConfigService
        function onLoadedChanged() {
            root.maybePopulateDefaultPins();
            root.rebuildDockModel();
        }
        function onPinnedAppsChanged() {
            root.rebuildDockModel();
        }
        function onShowOnlyPinnedChanged() {
            root.rebuildDockModel();
        }
        function onShowRunningUnpinnedChanged() {
            root.rebuildDockModel();
        }
        function onShowSeparatorChanged() {
            root.rebuildDockModel();
        }
        function onShowDownloadsChanged() {
            root.rebuildDockModel();
        }
        function onShowTrashChanged() {
            root.rebuildDockModel();
        }
    }

    Connections {
        target: Hyprland
        function onActiveToplevelChanged() {
            dockRebuildDebounce.restart();
        }
        function onFocusedWorkspaceChanged() {
            hyprRefreshDebounce.restart();
        }
        function onFocusedMonitorChanged() {
            hyprRefreshDebounce.restart();
        }
        function onRawEvent(event) {
            if (!event) return;
            const n = event.name;
            if (n === "openwindow" || n === "closewindow" || n === "movewindow"
                || n === "movewindowv2" || n === "changefloatingmode"
                || n === "fullscreen" || n === "workspace" || n === "workspacev2"
                || n === "activespecial" || n === "windowtitle" || n === "windowtitlev2"
                || n === "activewindow" || n === "activewindowv2"
                || n === "urgent" || n === "monitoradded" || n === "monitorremoved") {
                hyprRefreshDebounce.restart();
            }
        }
    }

    Connections {
        target: Hyprland.toplevels
        function onValuesChanged() {
            hyprRefreshDebounce.restart();
        }
    }

    Component.onCompleted: {
        Hyprland.refreshMonitors();
        Hyprland.refreshWorkspaces();
        Hyprland.refreshToplevels();
        rebuildDesktopIndex();
        requestClientsFromHyprland();
        refreshDownloads();
        refreshTrash();
    }
}
