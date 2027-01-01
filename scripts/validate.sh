#!/usr/bin/env bash
set -euo pipefail

caller_root=$(git rev-parse --show-toplevel 2>/dev/null || true)
if [ -n "$caller_root" ]; then
  untracked_images=$(git -C "$caller_root" ls-files --others --exclude-standard -- 'images/*.nix')
  if [ -n "$untracked_images" ]; then
    echo "error: untracked image files are not visible to Nix flakes; git add them before validating:" >&2
    printf '%s\n' "$untracked_images" >&2
    exit 1
  fi
fi

repo_root='@repoRoot@'
if [ ! -d "$repo_root/scripts" ]; then
  repo_root=${caller_root:-$PWD}
fi
cd "$repo_root"
exec nix flake check
