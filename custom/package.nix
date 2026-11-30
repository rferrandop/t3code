# nixpkgs' t3code recipe, built from this checkout instead of an upstream tag.
# The result is still `t3code.override`-able (enableClaude, enableOpencode, ...).
{ pkgs, self }:
let
  inherit (pkgs) lib;

  hashes = lib.importJSON ./hashes.json;
  # An empty hash makes the next build fail with the correct one; see update-hashes.sh.
  hashOrFake = hash: if hash == "" then lib.fakeHash else hash;

  baseVersion = (lib.importJSON ../apps/server/package.json).version;
  version = "${baseVersion}-custom.${builtins.substring 0 8 self.lastModifiedDate}.g${
    self.shortRev or self.dirtyShortRev or "dirty"
  }";

  # Leave out what the build never reads, so editing it does not trigger a rebuild.
  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.difference ../. (
      lib.fileset.unions (
        map lib.fileset.maybeMissing [
          ../.repos
          ../.github
          ../custom
          ../flake.nix
          ../flake.lock
        ]
      )
    );
  };

  unwrapped = pkgs.t3code.unwrapped.overrideAttrs (prev: {
    inherit version src;

    # Public T3 Connect identifiers, the same ones upstream preview builds use.
    postPatch = prev.postPatch + ''
      cp .env.example .env
    '';

    pnpmDeps = pkgs.fetchPnpmDeps {
      pnpm = pkgs.pnpm_12;
      inherit (prev) pname pnpmWorkspaces;
      inherit version src;
      fetcherVersion = 5;
      hash = hashOrFake hashes.pnpmDeps;
    };

    meta = prev.meta // {
      changelog = "https://github.com/pingdotgg/t3code/releases";
    };
  });

  resourceMonitor = pkgs.rustPlatform.buildRustPackage {
    pname = "t3code-resource-monitor";
    inherit version src;
    sourceRoot = "source/native/resource-monitor";
    cargoHash = hashOrFake hashes.cargo;
    meta.mainProgram = "t3-resource-monitor";
  };
in
pkgs.t3code.override {
  t3code-unwrapped = unwrapped;
  t3code-resource-monitor = resourceMonitor;
}
