#!/usr/bin/env bash
# Recomputes the fixed-output hashes in custom/hashes.json. Run it after
# pnpm-lock.yaml or native/resource-monitor/Cargo.lock changes; CI runs it on
# every push to the custom branch.
set -euo pipefail

cd "$(dirname "$0")/.."
file=custom/hashes.json
# CI passes git+file://...?shallow=1, since Nix rejects shallow clones by default.
flake="${FLAKE:-.}"

set_hash() {
  jq --arg key "$1" --arg value "$2" '.[$key] = $value' "$file" >"$file.tmp"
  mv "$file.tmp" "$file"
}

# pnpm release binaries, one per platform package.nix maps a flake system to. They are
# fetched by URL, since another system's fetch cannot be built here.
pnpm_version="$(jq -r '.packageManager | ltrimstr("pnpm@") | split("+")[0]' package.json)"
if [[ "$(jq -r '.pnpm.version // ""' "$file")" != "$pnpm_version" ]]; then
  for platform in linux-x64-musl linux-arm64-musl darwin-arm64; do
    echo "Computing pnpm $pnpm_version $platform..." >&2
    url="https://github.com/pnpm/pnpm/releases/download/v$pnpm_version/pnpm-$platform.tar.gz"
    hash="$(nix store prefetch-file --json "$url" | jq -r .hash)"
    jq --arg platform "$platform" --arg hash "$hash" '.pnpm[$platform] = $hash' "$file" >"$file.tmp"
    mv "$file.tmp" "$file"
  done
  jq --arg version "$pnpm_version" '.pnpm.version = $version' "$file" >"$file.tmp"
  mv "$file.tmp" "$file"
fi

# An empty hash builds against lib.fakeHash, which never matches, so Nix
# always fetches and prints the real hash (a stale hash could hit the store).
for entry in "pnpmDeps:default.unwrapped.pnpmDeps" "cargo:default.resourceMonitor.cargoDeps"; do
  key="${entry%%:*}"
  attr="${entry#*:}"
  old="$(jq -r --arg key "$key" '.[$key]' "$file")"
  set_hash "$key" ""
  echo "Computing $key..." >&2
  if log="$(nix build --no-link "$flake#$attr" 2>&1)"; then
    set_hash "$key" "$old"
    echo "error: $flake#$attr built with a fake hash" >&2
    exit 1
  fi
  hash="$(grep -oE 'got: +sha256-[A-Za-z0-9+/=]+' <<<"$log" | tail -n 1 | grep -oE 'sha256-.*' || true)"
  if [[ -z "$hash" ]]; then
    set_hash "$key" "$old"
    echo "$log" >&2
    exit 1
  fi
  set_hash "$key" "$hash"
  echo "$key: $hash" >&2
done
