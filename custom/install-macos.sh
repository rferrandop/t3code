#!/usr/bin/env bash
# Installs or updates the custom build on macOS from the "custom-latest" draft
# release. Needs the GitHub CLI, signed in to an account that can see the
# fork's drafts: brew install gh && gh auth login
set -euo pipefail

repo="${T3CODE_CUSTOM_REPO:-rferrandop/t3code}"
# The per-user folder needs no admin rights; Launchpad and Spotlight index it too.
applications="${T3CODE_APPLICATIONS_DIR:-$HOME/Applications}"

if [[ "$(uname -m)" != "arm64" ]]; then
  echo "Only Apple silicon builds are produced (see .github/workflows/custom-build.yml)." >&2
  exit 1
fi

asset="$(gh api "repos/$repo/releases" --paginate --jq \
  '.[] | select(.draft and .tag_name == "custom-latest") | .assets[] | select(.name | endswith("-arm64.dmg")) | "\(.url) \(.name)"' |
  head -n 1)"
if [[ -z "$asset" ]]; then
  echo "No custom-latest draft release with an arm64 DMG in $repo." >&2
  exit 1
fi

work="$(mktemp -d)"
mount_point="$work/mount"
cleanup() {
  hdiutil detach -quiet "$mount_point" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

echo "Downloading ${asset#* }..."
gh api -H "Accept: application/octet-stream" "${asset%% *}" >"$work/app.dmg"

mkdir "$mount_point"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mount_point" "$work/app.dmg"
app="$(find "$mount_point" -maxdepth 1 -name '*.app' -print -quit)"
if [[ -z "$app" ]]; then
  echo "The DMG holds no .app bundle." >&2
  exit 1
fi
name="$(basename "$app")"

if [[ "$(osascript -e "application \"${name%.app}\" is running" 2>/dev/null)" == "true" ]]; then
  osascript -e "quit app \"${name%.app}\""
  while [[ "$(osascript -e "application \"${name%.app}\" is running")" == "true" ]]; do sleep 1; done
fi
mkdir -p "$applications"
rm -rf "${applications:?}/$name"
ditto "$app" "$applications/$name"
xattr -dr com.apple.quarantine "$applications/$name" 2>/dev/null || true

echo "Installed $applications/$name"
