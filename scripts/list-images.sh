#!/usr/bin/env bash
# shellcheck disable=SC2016
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

images=$(nix eval --json .#packages.x86_64-linux --apply 'packages: builtins.filter (name: name != "default") (builtins.attrNames packages)')
printf 'images=%s\n' "$images" >> "${GITHUB_OUTPUT:-/dev/null}"
