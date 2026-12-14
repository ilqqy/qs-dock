# QS Dock — macOS-style Dock for Hyprland (Quickshell + QML)

A sleek, hardware-accelerated macOS-inspired dock for **Hyprland (Wayland)** built with **Quickshell 0.3+ / Qt 6 / QML**. Features live **Pywal** theming, 240 FPS Apple-style magnification physics, iOS-style context menus, a macOS Downloads stack & Trash section, Drag & Drop reordering, and a full graphical Settings window.

Supports both **Hyprland 0.55+ (Lua)** and classic `hyprland.conf`.

---

## Screenshot

![QS Dock Settings](assets/settings.png)

---

## Features

- **macOS / iOS Visual Language**: Floating frosted-glass pill centered at the bottom edge of the screen with native Hyprland layer blur (`qs-dock` and `qs-dock-menu`), dual glass border, top specular highlight, and dynamic pill sizing.
- **Apple-Inspired 240 FPS Animation Physics**:
  - Icons and spacing adapt to each screen, with room for the magnification wave. The Wayland input region follows the rounded panel and protruding icons.
  - Smooth CoreAnimation `cubic-bezier` slide-in/out transitions.
  - Elastic gravity-based launch bounce with press anticipation.
  - Smooth Drag & Drop reordering for pinned apps.
- **macOS-Style Downloads Stack & Trash**:
  - Recent files from `~/Downloads` in a floating iOS-style popover with image & SVG thumbnails, file sizes, timestamps, and one-click open.
  - Drag a row into an application that accepts file drops. To copy local files into `~/Downloads`, drag them to the bottom edge, wait for the dock to appear, and release over the highlighted Downloads icon. Existing files are never overwritten.
  - Live Trash indicator (`user-trash` / `user-trash-full`) with right-click *Empty Trash* action.
- **iOS `UIContextMenu`-Style Context Menus**:
  - Crisp SF-style vector icons, grouped sections, open window list with focus & individual close buttons, *New Window*, *Pin / Unpin*, *Close*, *Add Application*, and *Dock Settings*.
- **Smart Workspace Visibility**:
  - By default, the dock hides on every workspace. Hold the pointer at the bottom pixel for 40 ms to reveal it (except the outer 8 pixels at either corner). Leaving for 150 ms hides it unless a menu, download stack or drag is active. Fullscreen `hide` adds 120 ms to nonzero reveal delays.
  - Auto-hide, workspace-based hiding and Intellihide are mutually exclusive. Turn all three off for a persistent dock.
- **Live Pywal Integration**:
  - Watches `~/.cache/wal/colors.json` and smoothly transitions colors without restarting.
  - Automatic WCAG contrast calculation for legibility on both dark and light wallpapers.
  - Original application icons are never tinted.
  - Built-in fallback palette plus a Custom Palette mode with 6 presets.
- **Native Hyprland & XDG Integration**:
  - App discovery via Quickshell's `DesktopEntries` API (Nix, Flatpak, XDG, Steam games, and Web Apps / PWAs).
  - Compatible with Hyprland 0.55+ Lua and classic `hyprland.conf`.
  - Precise Wayland input mask (`Region`) so transparent areas around the dock never intercept clicks.
- **Graphical Settings Window** (*Apps*, *Appearance*, *Behavior* tabs): all changes apply live and are atomically persisted to `$XDG_CONFIG_HOME/qs-dock/config.json`.

---

## Project Structure

| File | Description |
| --- | --- |
| `shell.qml` | Entry point (`ShellRoot`), monitor `Variants`, lazy `Settings` loader, `IpcHandler` |
| `Dock.qml` | Floating dock bar (`PanelWindow`, `WlrLayershell`), input mask, auto-/smart-hide, Drag & Drop, tooltip |
| `DockIcon.qml` | App icon delegate, cosine magnification wave, launch bounce, running indicators, pointer handling |
| `DockContextMenu.qml` | iOS `UIContextMenu`-style context menu (`PanelWindow` + `HyprlandFocusGrab`) |
| `DownloadsPopup.qml` | Recent `~/Downloads` popover stack with image & SVG thumbnails |
| `Settings.qml` | macOS System Settings-style graphical configuration window (`FloatingWindow`) |
| `AppPicker.qml` | Searchable installed-apps picker (Nix, Flatpak, XDG) with category filters |
| `AppService.qml` | Singleton service: `DesktopEntries` indexing, event-driven Hyprland window sync, overlap detection |
| `ThemeService.qml` | Singleton service: live Pywal file watcher, WCAG contrast adaptation, smooth color transitions |
| `ConfigService.qml` | Singleton service: XDG JSON persistence and systemd autostart management |
| `flake.nix`, `nix/` | Nix package wrapper, `nix run`, `devShell`, Home Manager & NixOS modules |

---

## Quick Start

### Option 1 — via `nix run` (recommended)

Directly from GitHub:

```bash
nix run github:ilqqy/qs-dock
```

Or from a local checkout:

```bash
nix run ~/qs-dock
```

### Option 2 — directly with an existing `quickshell` installation

```bash
quickshell --path ~/qs-dock --no-duplicate
```

---

## Hyprland Frosted-Glass Blur Rules

QS Dock uses the `qs-dock` and `qs-dock-menu` `wlr-layer-shell` namespaces. Add the following layer rules to enable native Hyprland frosted-glass blur and disable Hyprland's default layer slide animation (since QS Dock animates itself in QML).

Disabling blur in Appearance switches to `qs-dock-plain` and `qs-dock-menu-plain`. Keep these namespaces outside your blur rules.

### For `hyprland.lua` (Hyprland 0.55+)

```lua
layer("qs-dock", {
  blur = true,
  ignore_alpha = 0.15,
  no_anim = true,
})
layer("qs-dock-menu", {
  blur = true,
  ignore_alpha = 0.15,
  no_anim = true,
})

-- Optional: float and center the Settings window
window({ title = "^QS Dock — Настройки$" }, {
  float = true,
  center = true,
  size = { 860, 650 },
})
```

### For classic `hyprland.conf`

```ini
layerrule = blur, qs-dock
layerrule = ignorealpha 0.15, qs-dock
layerrule = noanim, qs-dock

layerrule = blur, qs-dock-menu
layerrule = ignorealpha 0.15, qs-dock-menu
layerrule = noanim, qs-dock-menu
```

---

## Installation with Nix Flakes & Home Manager

1. Add the flake input to your `flake.nix`:

```nix
inputs = {
  qs-dock = {
    url = "github:ilqqy/qs-dock";
    inputs.nixpkgs.follows = "nixpkgs";
  };
};
```

2. Import and enable the Home Manager module:

```nix
imports = [
  inputs.qs-dock.homeManagerModules.default
];

programs.qs-dock = {
  enable = true;
  autostart = true; # automatically starts with hyprland-session.target
};
```

3. Rebuild your system (`nixos-rebuild switch` or `home-manager switch`).

---

## CLI & IPC Control

While QS Dock is running, you can control it from the terminal or Hyprland keybinds:

```bash
# Toggle the graphical Settings window
qs-dock --settings
# or directly via qs:
qs --path /path/to/qs-dock ipc call dock toggleSettings

# Show / hide / toggle the dock
qs-dock --toggle
qs-dock --show
qs-dock --hide

# Force-reload the Pywal palette
qs-dock --reload-theme

# Print live dock status as JSON
qs-dock --status
```

With auto-hide enabled, `--show` reveals the dock for two seconds or until you enter it, then normal hover behavior resumes. This works even with edge reveal disabled. `--hide` closes both menus and disables edge reveal until the next `--show` or `--toggle`.

Open Settings by **right-clicking any icon or the dock background → Settings**. If the user service is a symlink, manage autostart through Home Manager or systemd.

### Mouse Actions

- **Left Click**: Launch the app, focus its running window, or cycle through multiple windows of the same app.
- **Middle Click**: Always open a new window of the app.
- **Right Click**: Open the context menu (open windows list, new window, pin/unpin, close, settings).
- **Drag (Left Click + drag left/right)**: Reorder pinned icons.

---

## Pywal Integration

QS Dock watches `$XDG_CACHE_HOME/wal/colors.json` (default: `~/.cache/wal/colors.json`).
Whenever you switch wallpapers with `wal -i ...` (or any Pywal-compatible wallpaper tool), the dock surface, borders, indicators, context menus, and Settings window smoothly transition to the new palette without restarting Quickshell.

You can also switch to a **Custom Palette** under **Settings → Appearance → Color Palette** and pick from 6 built-in presets or enter custom hex colors.

---

## Configuration (XDG)

All settings are saved to:

```text
~/.config/qs-dock/config.json
```

(or `$XDG_CONFIG_HOME/qs-dock/config.json`). Changes made in the Settings UI apply immediately and are saved atomically.

---

## Uninstall

1. If you enabled autostart manually via the Settings window:
   ```bash
   systemctl --user disable --now qs-dock.service
   rm -f ~/.config/systemd/user/qs-dock.service
   systemctl --user daemon-reload
   ```
2. If you installed via Home Manager, remove `programs.qs-dock` and the `qs-dock` flake input, then rebuild.
3. Optionally remove the saved config:
   ```bash
   rm -rf ~/.config/qs-dock
   ```

---

## Performance

Measured on NixOS + Hyprland 0.57.2 + Quickshell 0.3.2 (AMD RX 9060 XT, 240 Hz display):

- **Idle**: `0.00%` CPU, ~`56 MB` private memory (systemd cgroup) / ~`180 MB` RSS including shared Qt 6 & Mesa libraries.
- **Continuous magnification wave at 240 FPS**: ~`6.9%` of a single CPU core.
- **Settings window**: loaded lazily via `LazyLoader` only when opened and unloaded on close.

---

## License

Licensed under the [MIT](LICENSE) license.
