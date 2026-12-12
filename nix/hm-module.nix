self: {
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkOption mkIf types literalExpression;
  cfg = config.programs.qs-dock;
in {
  options.programs.qs-dock = {
    enable = mkEnableOption "QS Dock, a macOS-style Wayland dock for Hyprland built with Quickshell";

    package = mkOption {
      type = types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
      defaultText = literalExpression "qs-dock.packages.\${pkgs.stdenv.hostPlatform.system}.default";
      description = "The qs-dock package to install.";
    };

    autostart = mkOption {
      type = types.bool;
      default = true;
      description = "Start qs-dock automatically with the Hyprland systemd user session (hyprland-session.target).";
    };
  };

  config = mkIf cfg.enable {
    home.packages = [cfg.package];

    systemd.user.services.qs-dock = mkIf cfg.autostart {
      Unit = {
        Description = "QS Dock (macOS-style Wayland Dock)";
        PartOf = ["hyprland-session.target"];
        After = ["hyprland-session.target"];
      };

      Service = {
        Type = "simple";
        Environment = ["QSG_USE_SIMPLE_ANIMATION_DRIVER=1"];
        ExecStart = "${cfg.package}/bin/qs-dock";
        Restart = "on-failure";
        RestartSec = 2;
      };

      Install = {
        WantedBy = ["hyprland-session.target"];
      };
    };
  };
}
