{
  description = "Claude Desktop (Linux beta) packaged for NixOS";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems =
        f:
        lib.genAttrs systems (
          system:
          f (
            import nixpkgs {
              inherit system;
              config.allowUnfreePredicate = pkg: lib.getName pkg == "claude-desktop";
            }
          )
        );
    in
    {
      overlays.default = final: _prev: {
        claude-desktop = final.callPackage ./package.nix { };
      };

      nixosModules.default = import ./module.nix { inherit self; };
      nixosModules.claude-desktop = self.nixosModules.default;

      packages = forAllSystems (pkgs: rec {
        claude-desktop = pkgs.callPackage ./package.nix { };
        default = claude-desktop;
      });

      checks = forAllSystems (
        pkgs:
        let
          package = self.packages.${pkgs.stdenv.hostPlatform.system}.claude-desktop;
        in
        {
          inherit package;
          # Every bundled binary and library must find all of its shared libraries.
          libs = pkgs.runCommand "claude-desktop-check-libs" { nativeBuildInputs = [ pkgs.patchelf ]; } ''
            bash ${./scripts/check-libs.sh} ${package}
            touch $out
          '';
        }
      );

      formatter = forAllSystems (pkgs: pkgs.nixfmt);
    };
}
