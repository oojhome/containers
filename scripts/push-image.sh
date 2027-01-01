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
expected_repository="ghcr.io/oojhome/${image}-public"
if [ "$repository" != "$expected_repository" ]; then
  echo "error: repository ${repository} does not match expected ${expected_repository}" >&2
  exit 1
fi

embedded_image=$(tar -xOzf "$tarball" manifest.json | jq -r '.[0].RepoTags[0] // empty')
if [ -z "$embedded_image" ]; then
  echo "error: no embedded image tag found in ${tarball}" >&2
  exit 1
fi
case "$embedded_image" in
  "${repository}:"*) ;;
  *)
    echo "error: tarball image ${embedded_image} does not match expected repository ${repository}" >&2
    exit 1
    ;;
esac

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT
auth_file="$tmpdir/auth.json"
sha_digest_file="$tmpdir/digest-sha"
latest_digest_file="$tmpdir/digest-latest"

printf '%s\n' "$GITHUB_TOKEN" | skopeo login ghcr.io -u "$GITHUB_ACTOR" --password-stdin --authfile "$auth_file"
skopeo copy --authfile "$auth_file" --digestfile "$sha_digest_file" "docker-archive:${tarball}" "docker://${repository}:${tag}"
skopeo copy --authfile "$auth_file" --digestfile "$latest_digest_file" "docker-archive:${tarball}" "docker://${repository}:latest"

sha_digest=$(cat "$sha_digest_file")
latest_digest=$(cat "$latest_digest_file")
if [ -z "$sha_digest" ] || [ -z "$latest_digest" ]; then
  echo "error: missing digest for ${repository}" >&2
  exit 1
fi
if [ "$sha_digest" != "$latest_digest" ]; then
  echo "error: ${repository}:${tag} digest ${sha_digest} does not match :latest digest ${latest_digest}" >&2
  exit 1
fi

verify_tag() {
  local ref=$1 expected=$2 actual
  actual="sha256:$(skopeo inspect --raw --authfile "$auth_file" "docker://${repository}:${ref}" | sha256sum | cut -d' ' -f1)"
  if [ "$actual" != "$expected" ]; then
    echo "error: ${repository}:${ref} digest ${actual} does not match ${expected}" >&2
    return 1
  fi
}

verify_tag "$tag" "$sha_digest"
verify_tag latest "$latest_digest"

echo "Pushed ${repository}@${sha_digest} (${tag}, latest)"

{
  echo "### ${image}"
  echo '```'
  echo "${repository}:latest@${sha_digest}"
  echo "${repository}:${tag}@${sha_digest}"
  echo '```'
} >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
