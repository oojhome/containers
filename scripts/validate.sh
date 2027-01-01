#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -gt 0 ]; then
  exec shellcheck "$@"
fi

# Replaced with the flake source path by the validate wrapper.
cd "@repoRoot@"
shellcheck scripts/*.sh
exec nix flake check
