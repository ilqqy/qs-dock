{
  description = "QS Dock — macOS-inspired Wayland Dock for Hyprland written in Quickshell + QML (Qt 6) with Pywal integration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  };

  outputs = {
    self,
    nixpkgs,
  }: let
    systems = ["x86_64-linux" "aarch64-linux"];
    forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
  in {
    packages = forAllSystems (pkgs: let
      qs-dock = pkgs.callPackage ./nix/package.nix {};
    in {
      default = qs-dock;
      inherit qs-dock;
    });

    apps = forAllSystems (pkgs: {
      default = {
        type = "app";
        program = "${self.packages.${pkgs.stdenv.hostPlatform.system}.default}/bin/qs-dock";
        meta.description = "Launch QS Dock on Wayland / Hyprland";
      };
    });

    devShells = forAllSystems (pkgs: {
      default = pkgs.mkShell {
        packages = [
          pkgs.quickshell
          pkgs.qt6.qtdeclarative
          pkgs.jq
        ];

        shellHook = ''
          export QML_IMPORT_PATH="${pkgs.quickshell}/lib/qt-6/qml''${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
          export QML2_IMPORT_PATH="$QML_IMPORT_PATH"
          export QSG_USE_SIMPLE_ANIMATION_DRIVER="''${QSG_USE_SIMPLE_ANIMATION_DRIVER:-1}"
        '';
      };
    });

    homeManagerModules = {
      default = import ./nix/hm-module.nix self;
      qs-dock = self.homeManagerModules.default;
    };

    nixosModules = {
      default = import ./nix/nixos-module.nix self;
      qs-dock = self.nixosModules.default;
    };
  };
}
