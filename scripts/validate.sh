#!/usr/bin/env bash
set -euo pipefail

# Replaced with the flake source path by the validate app wrapper.
cd "@repoRoot@"
exec nix flake check
