# Personal T3 Code build

An unofficial personal fork of [pingdotgg/t3code](https://github.com/pingdotgg/t3code): upstream `main` plus my own changes, built for NixOS (Nix flake), macOS (DMG from CI), and Windows (installer from CI). It is not affiliated with T3 Tools, Inc. Builds keep the T3 Code name and icons, so they stay private: macOS and Windows builds go to a draft release, never a published one (see [TRADEMARK.md](../TRADEMARK.md)).

## Branches

- `custom` (default branch): upstream plus my changes. Commit customizations here.
- `main`: a read-only mirror of upstream `main`. `git diff main...custom` shows exactly what I changed.

Everything fork-specific lives in `custom/`, `flake.nix`, `flake.lock`, `.github/workflows/custom-*.yml`, and `.agents/skills/custom-*/`, so upstream merges never touch it. Keep customizations small and in as few upstream files as possible; every edited upstream line is a future merge conflict.

## Automation

- **Custom build** (every push to `custom`): refreshes `custom/hashes.json` when lockfiles move, builds the Nix package, and replaces the `custom-latest` draft release with a new macOS arm64 DMG and Windows x64 installer.

## Syncing upstream

Syncing is done by hand, on demand. Agents can run the `custom-upstream-sync` skill, which follows these steps:

```sh
git remote add upstream https://github.com/pingdotgg/t3code.git  # once
git fetch upstream
git switch custom
git merge upstream/main      # resolve conflicts, then commit
git push origin custom       # Custom build refreshes the Nix hashes
git push origin upstream/main:refs/heads/main
```

Custom build must stay enabled so every push to `custom` builds; it has been found disabled before, which silently stops builds. Upstream's workflows need pingdotgg's runners and secrets, and new ones arrive enabled. On each sync, enable the `custom-*` workflows before pushing, then disable every other active one after pushing:

```sh
gh workflow list -R rferrandop/t3code --all --json id,path,state --jq \
  '.[] | select(.state != "active" and (.path | test("^\\.github/workflows/custom-"))) | .id' |
  xargs -rn1 gh workflow enable -R rferrandop/t3code
gh workflow list -R rferrandop/t3code --all --json id,path,state --jq \
  '.[] | select(.state == "active" and (.path | test("^\\.github/workflows/custom-") | not)) | .id' |
  xargs -rn1 gh workflow disable -R rferrandop/t3code
```

Make `custom` the default branch so its workflows are the ones GitHub shows.

## NixOS

Add the flake as an input and install its package (home-manager or `environment.systemPackages`):

```nix
# flake.nix
inputs.t3code.url = "github:rferrandop/t3code";

# home.nix
home.packages = [
  inputs.t3code.packages.${pkgs.stdenv.hostPlatform.system}.default
  # or, with more agent CLIs on PATH:
  # (inputs.t3code.packages.${pkgs.stdenv.hostPlatform.system}.default.override { enableClaude = true; })
];
```

Update with `nix flake update t3code`, then switch. The package is nixpkgs' `t3code` recipe built from this branch, pinned to this flake's own nixpkgs, since `custom/hashes.json` is computed against it. Don't make the input follow your nixpkgs. Run `nix flake update nixpkgs` here when nixpkgs' recipe needs to move, for example when upstream changes Electron or Node versions.

Run `custom/update-hashes.sh` after changing dependencies locally if you want to build before pushing.

## macOS

Install or update the newest build (needs `gh auth login` with access to this repo's drafts):

```sh
curl -fsSL https://raw.githubusercontent.com/rferrandop/t3code/custom/custom/install-macos.sh | bash
```

It installs to `~/Applications/T3 Code (Beta).app`, which needs no admin rights; set `T3CODE_APPLICATIONS_DIR=/Applications` to install system-wide instead. The build uses the official app id and name, so it keeps the official app's data and settings. If the official app is still in `/Applications`, delete it, or at least never run both at once: they share the same data, and Spotlight may open either one.

- The build is ad hoc signed. In-app updates are off, so run the script again to update.
- After each update macOS may ask again for Keychain access ("T3 Code Safe Storage") and for privacy permissions. Choose **Always Allow**.
- Passkey sign-in for T3 Connect needs the official signed app.

## Windows

Download and run the newest installer (needs `gh auth login` with access to this repo's drafts):

```powershell
gh release download custom-latest --pattern '*-x64.exe' --output "$env:TEMP\t3-custom.exe" --clobber
& "$env:TEMP\t3-custom.exe"
```

The build is unsigned, so SmartScreen warns on first launch. It uses the official app id and product name, so installing it replaces an official installation and keeps that build's data and settings. In-app updates are off, so download the installer again to update.
