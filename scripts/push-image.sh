#!/usr/bin/env bash
set -euo pipefail

image=${1:?usage: push-image.sh <image>}
: "${GITHUB_TOKEN:?GITHUB_TOKEN is not set}"
: "${GITHUB_ACTOR:?GITHUB_ACTOR is not set}"
: "${GITHUB_SHA:?GITHUB_SHA is not set}"

cd "$(dirname "${BASH_SOURCE[0]}")/.."

tag="sha-${GITHUB_SHA:0:7}"
repository="ghcr.io/oojhome/${image}-public"
digest_file=$(mktemp)
trap 'rm -f "$digest_file"' EXIT

echo "$GITHUB_TOKEN" | nix develop --command skopeo login ghcr.io -u "$GITHUB_ACTOR" --password-stdin
nix develop --command skopeo copy --digestfile "$digest_file" "docker-archive:result" "docker://${repository}:${tag}"
nix develop --command skopeo copy "docker-archive:result" "docker://${repository}:latest"

digest=$(cat "$digest_file")
echo "Pushed ${repository}@${digest}"

{
  echo "### ${image}"
  echo '```'
  echo "${repository}@${digest}"
  echo '```'
} >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
