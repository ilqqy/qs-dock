//@ pragma UseQApplication

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

ShellRoot {
    id: root

    // Determine which monitors should host a Dock instance
    readonly property var activeScreens: {
        const screens = Quickshell.screens || [];
        if (screens.length === 0)
            return [];

        const mode = ConfigService.monitorMode;
        if (mode === "all")
            return screens;

        if (mode === "specific" && ConfigService.selectedMonitor.length > 0) {
            for (let i = 0; i < screens.length; i++) {
                if (screens[i].name === ConfigService.selectedMonitor)
                    return [screens[i]];
            }
        }

        if (mode === "focused" && Hyprland.focusedMonitor) {
            const fname = Hyprland.focusedMonitor.name;
            for (let i = 0; i < screens.length; i++) {
                if (screens[i].name === fname)
                    return [screens[i]];
            }
        }

        // Default "primary": prefer landscape monitor (e.g. DP-2) if multiple screens exist
        for (let i = 0; i < screens.length; i++) {
            if (screens[i].width >= screens[i].height)
                return [screens[i]];
        }
        return [screens[0]];
    }

    // Layer-shell namespaces are fixed when a surface is created.
    Variants {
        id: dockVariants
        model: root.activeScreens.map(s => ({ output: s, blur: ConfigService.enableBlur }))

        delegate: Dock {
            required property var modelData
            targetScreen: modelData.output
            blurEnabled: modelData.blur
        }
    }

    // Settings window loaded lazily on demand (zero idle RAM/GPU)
    LazyLoader {
        active: ConfigService.settingsOpen

        Settings {
            onClosedByUser: ConfigService.settingsOpen = false
        }
    }

    // IPC interface for CLI, keybindings, and external control:
    //   qs -p . ipc call dock toggleDock|showDock|hideDock|toggleSettings|reloadTheme|status
    IpcHandler {
        target: "dock"

        function toggleDock(): void {
            if (dockVariants.instances.some(d => d.visible && !d.dockHidden))
                hideDock();
            else
                showDock();
        }

        function showDock(): void {
            ConfigService.forceHidden = false;
            for (const dock of dockVariants.instances)
                dock.revealManually();
        }

        function hideDock(): void {
            ConfigService.forceHidden = true;
        }

        function toggleSettings(): void {
            ConfigService.settingsOpen = !ConfigService.settingsOpen;
        }

        function openMenu(index: int): void {
            if (ConfigService.forceHidden) return;
            const inst = dockVariants.instances;
            if (inst && inst.length > 0 && inst[0]) {
                inst[0].openContextMenuForIndex(index);
            }
        }

        function closeMenu(): void {
            const inst = dockVariants.instances;
            if (inst) {
                for (let i = 0; i < inst.length; i++) {
                    if (inst[i]) inst[i].closeContextMenu();
                }
            }
        }

        function openDownloads(): void {
            if (ConfigService.forceHidden) return;
            const inst = dockVariants.instances;
            if (inst && inst.length > 0 && inst[0]) {
                inst[0].openDownloadsPopup();
            }
        }

        function reloadTheme(): void {
            ThemeService.reloadPywal();
        }

        function status(): string {
            const inst = dockVariants.instances;
            const d0 = (inst && inst.length > 0) ? inst[0] : null;
            const shown = inst.some(d => d.visible && !d.dockHidden);
            const hovered = inst.find(d => d.visible && !d.dockHidden && d.pointerActive);
            return JSON.stringify({
                visible: shown,
                forceHidden: ConfigService.forceHidden,
                dockHidden: !shown,
                menuOpen: inst.some(d => d.menuOpen),
                pointerActive: !!hovered,
                hoveredName: hovered ? hovered.hoveredName : "",
                settingsOpen: ConfigService.settingsOpen,
                themeMode: ConfigService.themeMode,
                pywalAvailable: ThemeService.pywalAvailable,
                autoHide: ConfigService.autoHide,
                hideWhenOccupied: ConfigService.hideWhenOccupied,
                workspaceHasWindows: d0 ? d0.workspaceHasWindows : false,
                smartHide: ConfigService.smartHide,
                pinnedCount: ConfigService.pinnedApps.length,
                dockItemCount: AppService.dockItems.length,
                monitors: root.activeScreens.map(s => s.name)
            });
        }
    }
}
