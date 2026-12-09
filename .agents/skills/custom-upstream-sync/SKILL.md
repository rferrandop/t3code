---
name: custom-upstream-sync
description: Sync this personal fork (rferrandop/t3code) with upstream pingdotgg/t3code by merging upstream main into `custom`, resolving conflicts, pushing `custom`, mirroring `main`, and disabling newly arrived upstream workflows. Use when asked to sync, update, or pull the latest upstream (or "origin repo") changes into the fork.
---

# Sync the fork with upstream

`custom` is upstream `main` plus the fork's changes. The fork's `main` is a read-only mirror of upstream `main`. Syncs happen by hand from an agent session: there is no scheduled sync workflow, so don't run or recreate one. [custom/README.md](../../../custom/README.md) has the same steps for humans.

In a sync request, "upstream" or "the origin repo" means pingdotgg/t3code (remote `upstream`). The git remote `origin` is the fork.

## 1. Prepare

```sh
git remote get-url upstream || git remote add upstream https://github.com/pingdotgg/t3code.git
git fetch upstream && git fetch origin
```

Fetching upstream can take several minutes. Run it in the background and wait for it to finish.

- Be on `custom` with a clean tree. If the tree is dirty, stop and ask; don't stash the user's work.
- `git merge --ff-only origin/custom`. Custom build pushes `chore(custom): refresh Nix dependency hashes` commits after builds, so local `custom` is often behind.
- `git log --oneline custom..upstream/main`. If it's empty, nothing needs merging; still run steps 4–6 so workflow states and the mirror are current.

## 2. Merge

```sh
sha=$(git rev-parse --short=10 upstream/main)
git merge --no-ff upstream/main -m "Merge upstream pingdotgg/t3code@${sha}"
```

Keep the `${sha}` braces: zsh mangles `$sha:...` expansions.

## 3. Resolve conflicts

The fork's own files (`custom/`, `flake.nix`, `flake.lock`, `.github/workflows/custom-*.yml`, `.agents/skills/custom-*`) never come from upstream. Conflicts come from upstream files the fork also edits; `git diff upstream/main...custom --stat` lists them.

- Keep both intents: upstream's change and the fork's feature. Read the upstream commit (`git log upstream/main -- <file>`) before choosing. Never resolve with a blanket `--ours` or `--theirs`.
- i18n JSON: keep both sides' keys, then run `vp run i18n:generate` and `vp run i18n:check`.
- Lockfiles: take upstream's version and reinstall with `vp i`. Don't hand-edit them.
- If upstream rewrote code a fork feature depends on, port the feature onto the new shape. If that amounts to a redesign, stop and ask.

Files that merge cleanly can still break: upstream has re-added a variable the fork also declared, and switched `gt("…")` calls to `` gt`…` `` tagged templates. Custom build doesn't typecheck, so always verify locally, even after a clean merge:

- `vp run typecheck` in every package the fork touches (`git diff upstream/main...HEAD --stat`), and `vp test run` on the fork's tests and on the files you resolved. Don't run repo-wide checks.
- `node scripts/i18n-check.ts`. If upstream changed how message keys are hashed, rename the fork's keys in every locale catalog to the new hashes and keep their values. Don't commit `gt generate`'s output as-is: it reformats whole catalogs.
- `vp fmt --check` and `vp lint` on the files you edited.

Finish with `git commit --no-verify`. The pre-commit hook would format and lint all of upstream's staged files.

### Toolchain on NixOS

The NixOS machine has no Node or pnpm installed, and generic Linux binaries don't run there. Set up the checks in the scratchpad:

- Node: `nix build --no-link --print-out-paths github:NixOS/nixpkgs/nixpkgs-unstable#nodejs_26`; use the version `engines.node` asks for.
- pnpm ships only as a native binary. Running nixpkgs' `pnpm_12` once downloads the `packageManager` version under `~/.local/share/pnpm/package-manager-store/`. Copy that `pnpm` binary to the scratchpad and `patchelf --set-interpreter <glibc>/lib/ld-linux-x86-64.so.2 --set-rpath <glibc>/lib:<gcc.cc.lib>/lib` it. Put it and Node on `PATH`, and set `npm_config_manage_package_manager_versions=false`.
- `pnpm install --frozen-lockfile`, then patch `node_modules/.pnpm/@effect+tsgo-linux-x64@*/…/tsrs` the same way. Patch a copy and `mv` it into place, because the file is hard-linked into pnpm's store.
- Install's `prepare` sets `core.hooksPath`, and the hook can't find `node` in the user's shell. Run `git config --unset core.hooksPath` and remove `.vite-hooks/_` before handing back.

## 4. Enable the fork's workflows

Custom build must run on every push to `custom`. It has been found `disabled_manually` more than once, which silently stops builds. Before pushing, enable every `custom-*` workflow:

```sh
gh workflow list -R rferrandop/t3code --all --json id,path,state --jq \
  '.[] | select(.state != "active" and (.path | test("^\\.github/workflows/custom-"))) | .id' |
  xargs -rn1 gh workflow enable -R rferrandop/t3code
```

## 5. Push

```sh
git push origin custom
git push origin upstream/main:refs/heads/main
```

The mirror push must be a fast-forward. If it's rejected, something was committed to the fork's `main`: stop and ask instead of forcing.

Pushing `custom` starts Custom build. It commits refreshed `custom/hashes.json` back to `custom` when lockfiles moved, builds the Nix package, and replaces the macOS and Windows draft release. Confirm a run started for the pushed SHA (`gh run list -R rferrandop/t3code -w custom-build.yml -L 1`); if none did, start one with `gh workflow run custom-build.yml -R rferrandop/t3code --ref custom`. Link the run, but don't wait on it unless asked.

## 6. Disable upstream workflows

Upstream workflows fail without pingdotgg's runners and secrets, and new ones arrive enabled once pushed. After pushing, disable every active workflow that isn't `custom-*`:

```sh
gh workflow list -R rferrandop/t3code --all --json id,path,state --jq \
  '.[] | select(.state == "active" and (.path | test("^\\.github/workflows/custom-") | not)) | .id' |
  xargs -rn1 gh workflow disable -R rferrandop/t3code
```

## 7. Report

Say which upstream range was merged (old and new upstream SHA, commit count), each conflict and how it was resolved, the checks you ran, the workflows you enabled or disabled, and the Custom build run link.
