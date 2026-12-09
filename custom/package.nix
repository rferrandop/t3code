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

  # nixpkgs' pnpm_12 lags the pnpm that writes upstream's lockfile, and older 12.x releases
  # reject it as outdated, so build with that exact release. The Linux binaries are static.
  # update-hashes.sh refreshes hashes.json's per-platform hashes when packageManager moves.
  pnpmVersion = lib.head (
    lib.splitString "+" (lib.removePrefix "pnpm@" (lib.importJSON ../package.json).packageManager)
  );
  pnpmPlatform =
    {
      x86_64-linux = "linux-x64-musl";
      aarch64-linux = "linux-arm64-musl";
      aarch64-darwin = "darwin-arm64";
    }
    .${pkgs.stdenv.hostPlatform.system};
  pnpm = pkgs.stdenvNoCC.mkDerivation {
    pname = "pnpm";
    version = pnpmVersion;
    src = pkgs.fetchurl {
      url = "https://github.com/pnpm/pnpm/releases/download/v${pnpmVersion}/pnpm-${pnpmPlatform}.tar.gz";
      hash = hashOrFake (hashes.pnpm.${pnpmPlatform} or "");
    };
    sourceRoot = ".";
    dontStrip = true;
    dontPatchELF = true;
    # The binary finds the node-gyp payload in dist/ beside its resolved path.
    installPhase = ''
      mkdir -p $out/bin $out/libexec/pnpm
      cp -r pnpm dist $out/libexec/pnpm/
      ln -s $out/libexec/pnpm/pnpm $out/bin/pnpm
    '';
    passthru = { inherit (pkgs.pnpm_12) nodejs-slim; };
  };

  unwrapped = (pkgs.t3code.unwrapped.override { pnpm_12 = pnpm; }).overrideAttrs (prev: {
    inherit version src;

    # Upstream's dev server already defaults to 127.0.0.1, so nixpkgs' rewrite of
    # `explicitHost || "localhost"` finds nothing. Public T3 Connect identifiers below are
    # the same ones upstream preview builds use.
    postPatch =
      lib.replaceStrings
        [ "--replace-fail 'const host = explicitHost || \"localhost\";'" ]
        [ "--replace-quiet 'const host = explicitHost || \"localhost\";'" ]
        prev.postPatch
      + ''
        cp .env.example .env
      '';

    pnpmDeps = pkgs.fetchPnpmDeps {
      inherit pnpm;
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
