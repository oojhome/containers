#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
if [ -f "$script_dir/../flake.nix" ]; then
  # Standalone script: default to the checkout containing this script.
  default_root=$(cd "$script_dir/.." && pwd)
else
  # Flake app wrapper: require the caller checkout or an explicit path.
  default_root=""
fi

if [ "$#" -gt 1 ]; then
  echo "error: too many arguments; usage: nix run .#validate -- [checkout-path]" >&2
  exit 1
fi

if [ "$#" -eq 1 ]; then
  repo_root=$1
elif [ -n "$default_root" ]; then
  repo_root=$default_root
else
  caller_root=$(git rev-parse --show-toplevel 2>/dev/null || true)
  if [ -z "$caller_root" ]; then
    echo "error: not inside a git checkout; pass a checkout path explicitly: nix run .#validate -- <checkout-path>" >&2
    exit 1
  fi
  if [ ! -f "$caller_root/flake.nix" ] || [ ! -f "$caller_root/scripts/validate.sh" ]; then
    echo "error: current git checkout is not a containers checkout; pass a checkout path explicitly: nix run .#validate -- <checkout-path>" >&2
    exit 1
  fi
  repo_root=$caller_root
fi

if [ ! -d "$repo_root" ]; then
  echo "error: checkout path not found: ${repo_root}" >&2
  exit 1
fi
repo_root=$(cd "$repo_root" && pwd)
if [ ! -f "$repo_root/flake.nix" ]; then
  echo "error: ${repo_root} is not a containers checkout (missing flake.nix)" >&2
  exit 1
fi

if git -C "$repo_root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  untracked_images=$(git -C "$repo_root" ls-files --others --exclude-standard -- 'images/*.nix')
  if [ -n "$untracked_images" ]; then
    echo "error: untracked image files in ${repo_root} are not visible to Nix flakes; git add them before validating:" >&2
    printf '%s\n' "$untracked_images" >&2
    exit 1
  fi
fi

cd "$repo_root"
exec nix flake check
