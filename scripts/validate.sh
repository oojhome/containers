#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -gt 0 ]; then
  exec shellcheck "$@"
fi

shellcheck scripts/*.sh
exec nix flake check
