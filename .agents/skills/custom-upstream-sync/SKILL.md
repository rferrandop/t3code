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
- `git log --oneline custom..upstream/main`. If it's empty, nothing needs merging; still set workflow states and check that the mirror is current (steps 4 and 5).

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

A clean merge needs no local checks; Custom build covers it. After resolving code conflicts, verify what you touched: `vp i` (wait while `.t3/setup-running` names a live PID), `vp run typecheck`, and `vp test run <tests for the resolved files>`. Don't run repo-wide checks.

Finish with `git commit --no-edit`.

## 4. Set workflow states

Custom build must run on every push to `custom`. It has been found `disabled_manually` more than once, which silently stops builds. New upstream workflows arrive enabled and fail without pingdotgg's runners and secrets. Only `custom-*` workflows stay active. Run this before pushing so the push gets a build:

```sh
gh workflow list -R rferrandop/t3code --all --json id,path,state --jq \
  '.[] | select(.state != "active" and (.path | test("^\\.github/workflows/custom-"))) | .id' |
  xargs -rn1 gh workflow enable -R rferrandop/t3code
gh workflow list -R rferrandop/t3code --all --json id,path,state --jq \
  '.[] | select(.state == "active" and (.path | test("^\\.github/workflows/custom-") | not)) | .id' |
  xargs -rn1 gh workflow disable -R rferrandop/t3code
```

## 5. Push

```sh
git push origin custom
git push origin upstream/main:refs/heads/main
```

The mirror push must be a fast-forward. If it's rejected, something was committed to the fork's `main`: stop and ask instead of forcing.

Pushing `custom` starts Custom build. It commits refreshed `custom/hashes.json` back to `custom` when lockfiles moved, builds the Nix package, and replaces the macOS and Windows draft release. Confirm a run started for the pushed SHA (`gh run list -R rferrandop/t3code -w custom-build.yml -L 1`); if none did, start one with `gh workflow run custom-build.yml -R rferrandop/t3code --ref custom`. Link the run, but don't wait on it unless asked.

## 6. Report

Say which upstream range was merged (old and new upstream SHA, commit count), each conflict and how it was resolved, the checks you ran, the workflows you enabled or disabled, and the Custom build run link.
