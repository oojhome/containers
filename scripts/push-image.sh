#!/usr/bin/env bash
set -euo pipefail

image=${1:?usage: push-image <image> <tarball> <repository>}
tarball=${2:?usage: push-image <image> <tarball> <repository>}
repository=${3:?usage: push-image <image> <tarball> <repository>}
: "${GITHUB_TOKEN:?GITHUB_TOKEN is not set}"
: "${GITHUB_ACTOR:?GITHUB_ACTOR is not set}"
: "${GITHUB_SHA:?GITHUB_SHA is not set}"

if [ ! -f "$tarball" ]; then
  echo "error: tarball not found: ${tarball}" >&2
  exit 1
fi

tag="sha-${GITHUB_SHA:0:7}"
tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT
auth_file="$tmpdir/auth.json"
digest_file="$tmpdir/digest"

printf '%s\n' "$GITHUB_TOKEN" | skopeo login ghcr.io -u "$GITHUB_ACTOR" --password-stdin --authfile "$auth_file"
skopeo copy --authfile "$auth_file" --digestfile "$digest_file" --additional-tag "${repository}:latest" "docker-archive:${tarball}" "docker://${repository}:${tag}"

digest=$(cat "$digest_file")
if [ -z "$digest" ]; then
  echo "error: no digest written for ${repository}" >&2
  exit 1
fi

verify_tag() {
  local ref=$1 actual
  actual="sha256:$(skopeo inspect --raw --authfile "$auth_file" "docker://${repository}:${ref}" | sha256sum | cut -d' ' -f1)"
  if [ "$actual" != "$digest" ]; then
    echo "error: ${repository}:${ref} digest ${actual} does not match ${digest}" >&2
    return 1
  fi
}

verify_tag "$tag"
verify_tag latest

echo "Pushed ${repository}@${digest} (${tag}, latest)"

{
  echo "### ${image}"
  echo '```'
  echo "${repository}@${digest}"
  echo '```'
} >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
