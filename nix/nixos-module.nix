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
    enable = mkEnableOption "QS Dock system-wide installation";

    package = mkOption {
      type = types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
      defaultText = literalExpression "qs-dock.packages.\${pkgs.stdenv.hostPlatform.system}.default";
      description = "The qs-dock package to install.";
    };
  };

  config = mkIf cfg.enable {
    environment.systemPackages = [cfg.package];
  };
}
