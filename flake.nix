{
  description = "Silere, a quiet desktop shell for Hyprland, niri and Sway, built on Quickshell";

  # Silere needs Quickshell 0.3.2 or newer, which nixos-unstable has; nixos-25.11 ships 0.2.1
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forEachSystem = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forEachSystem (pkgs: rec {
        silere-shell = pkgs.callPackage ./nix/package.nix {
          rev = self.shortRev or self.dirtyShortRev or null;
        };
        default = silere-shell;
      });

      homeModules = rec {
        silere-shell = import ./nix/home-manager.nix self;
        default = silere-shell;
      };

      checks = forEachSystem (pkgs: import ./nix/checks.nix { inherit pkgs self; });
    };
}
