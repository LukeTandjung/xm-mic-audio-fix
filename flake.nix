{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    dankMaterialShell = {
      url = "github:AvengeMedia/DankMaterialShell/617bfcaca953d01271664b2b6a54a41090692cb4";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, dankMaterialShell, ... }:
    let
      forAllSystems = function:
        nixpkgs.lib.genAttrs nixpkgs.lib.systems.flakeExposed (
          system: function nixpkgs.legacyPackages.${system}
        );
    in
    {
      formatter = forAllSystems (pkgs: pkgs.alejandra);
      packages = forAllSystems (pkgs:
        let
          base = rec {
            devenv = pkgs.devenv;
            xm = pkgs.callPackage ./nix/xm.nix { };
            gwolves = pkgs.callPackage ./nix/gwolves.nix { };
            dms-plugin = pkgs.callPackage ./nix/dms-plugin.nix { };
            default = xm;
          };
        in
        base // nixpkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
          dms = dankMaterialShell.lib.mkDmsShell pkgs;
        });
    };
}
