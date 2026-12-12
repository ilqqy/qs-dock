{
  lib,
  stdenvNoCC,
  writeShellApplication,
  writeText,
  quickshell,
  inter,
}: let
  qmlSource = stdenvNoCC.mkDerivation {
    pname = "qs-dock-qml";
    version = "1.0.0";

    src = lib.fileset.toSource {
      root = ../.;
      fileset = lib.fileset.fileFilter (
        file: file.hasExt "qml" || file.hasExt "js" || file.name == "qmldir"
      ) ../.;
    };

    dontConfigure = true;
    dontBuild = true;

    installPhase = ''
      runHook preInstall
      mkdir -p "$out/share/qs-dock"
      cp -r ./. "$out/share/qs-dock/"
      runHook postInstall
    '';
  };

  fontsConf = writeText "qs-dock-fonts.conf" ''
    <?xml version="1.0"?>
    <!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
    <fontconfig>
      <include ignore_missing="yes">/etc/fonts/fonts.conf</include>
      <dir>${inter}/share/fonts</dir>
    </fontconfig>
  '';
in
  writeShellApplication {
    name = "qs-dock";

    runtimeInputs = [quickshell];

    text = ''
      QML_PATH="${qmlSource}/share/qs-dock"
      config_home="''${XDG_CONFIG_HOME:-$HOME/.config}"

      # Handle IPC subcommands cleanly if requested
      case "''${1:-}" in
        --help|-h)
          cat <<'EOF'
Usage: qs-dock [OPTION]

Options:
  (no args)        Start QS Dock (single instance via --no-duplicate)
  --settings       Toggle the graphical Settings window
  --toggle         Toggle Dock visibility
  --show           Show Dock
  --hide           Hide Dock
  --reload-theme   Reload Pywal color palette immediately
  --status         Print live Dock status as JSON
  --help, -h       Show this help message
EOF
          exit 0
          ;;
        --settings)
          exec qs --path "$QML_PATH" ipc call dock toggleSettings
          ;;
        --toggle)
          exec qs --path "$QML_PATH" ipc call dock toggleDock
          ;;
        --show)
          exec qs --path "$QML_PATH" ipc call dock showDock
          ;;
        --hide)
          exec qs --path "$QML_PATH" ipc call dock hideDock
          ;;
        --reload-theme)
          exec qs --path "$QML_PATH" ipc call dock reloadTheme
          ;;
        --status)
          exec qs --path "$QML_PATH" ipc call dock status
          ;;
      esac

      # Ensure Flatpak desktop entry export dirs are visible to DesktopEntries API
      for flatpak_dir in "$HOME/.local/share/flatpak/exports/share" "/var/lib/flatpak/exports/share"; do
        if [ -d "$flatpak_dir" ]; then
          case ":''${XDG_DATA_DIRS:-}:" in
            *":$flatpak_dir:"*) ;;
            *) export XDG_DATA_DIRS="''${XDG_DATA_DIRS:+$XDG_DATA_DIRS:}$flatpak_dir" ;;
          esac
        fi
      done

      # Follow user's GTK icon theme when QS_ICON_THEME is unset
      if [ -z "''${QS_ICON_THEME:-}" ]; then
        for gtk_settings in "$config_home/gtk-3.0/settings.ini" "$config_home/gtk-4.0/settings.ini"; do
          [ -r "$gtk_settings" ] || continue
          while IFS='=' read -r key value; do
            key=''${key//[[:space:]]/}
            [ "$key" = "gtk-icon-theme-name" ] || continue
            value=''${value#"''${value%%[![:space:]]*}"}
            value=''${value%"''${value##*[![:space:]]}"}
            if [ -n "$value" ]; then
              export QS_ICON_THEME="$value"
            fi
            break
          done <"$gtk_settings"
          [ -n "''${QS_ICON_THEME:-}" ] && break
        done
      fi

      export FONTCONFIG_FILE="''${FONTCONFIG_FILE:-${fontsConf}}"

      # Use QElapsedTimer-based scene graph animation driver so animations run at each
      # output's native refresh rate (e.g. 144/240/280 Hz) even in mixed-refresh multi-monitor setups
      export QSG_USE_SIMPLE_ANIMATION_DRIVER="''${QSG_USE_SIMPLE_ANIMATION_DRIVER:-1}"

      exec quickshell --path "$QML_PATH" --no-duplicate "$@"
    '';

    meta = {
      description = "macOS-inspired Wayland Dock for Hyprland built with Quickshell + QML";
      platforms = lib.platforms.linux;
      mainProgram = "qs-dock";
    };
  }
