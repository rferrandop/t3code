{
  description = "Personal T3 Code build: upstream pingdotgg/t3code plus local customizations";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      forAllSystems = nixpkgs.lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
    in
    {
      packages = forAllSystems (system: rec {
        t3code = import ./custom/package.nix {
          pkgs = nixpkgs.legacyPackages.${system};
          inherit self;
        };
        default = t3code;
      });
    };
}
