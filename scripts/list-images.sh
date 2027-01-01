#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

images=$(nix eval --json .#packages.x86_64-linux --apply builtins.attrNames)
printf 'images=%s\n' "$images" >> "${GITHUB_OUTPUT:-/dev/null}"
