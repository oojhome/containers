#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
if [ -f "$script_dir/../flake.nix" ]; then
  default_root=$(cd "$script_dir/.." && pwd)
else
  default_root=$(git rev-parse --show-toplevel 2>/dev/null || true)
  if [ -n "$default_root" ] && { [ ! -f "$default_root/flake.nix" ] || [ ! -f "$default_root/scripts/validate.sh" ]; }; then
    default_root=""
  fi
fi

if [ "$#" -gt 1 ]; then
  echo "error: too many arguments; usage: nix run .#test -- [checkout-path]" >&2
  exit 1
fi
repo_root=${1:-$default_root}
if [ -z "$repo_root" ] || [ ! -d "$repo_root" ]; then
  echo "error: pass a containers checkout path: nix run .#test -- <checkout-path>" >&2
  exit 1
fi
repo_root=$(cd "$repo_root" && pwd)
if [ ! -f "$repo_root/flake.nix" ]; then
  echo "error: ${repo_root} is not a containers checkout (missing flake.nix)" >&2
  exit 1
fi

tmp_root=$(mktemp -d)
trap 'rm -rf "$tmp_root"' EXIT
tests=0

commit_dir() {
  local dir=$1 message=$2
  GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com \
    GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com \
    git -C "$dir" commit -qm "$message"
}

make_checkout() {
  local dest=$1
  mkdir -p "$dest"
  cp -a "$repo_root/flake.nix" "$repo_root/flake.lock" "$repo_root/images" "$repo_root/scripts" "$dest/"
  git -C "$dest" init -q
  git -C "$dest" add -A
  commit_dir "$dest" init
}

expect_fail() {
  local name=$1 expected=$2
  shift 2
  local output status
  set +e
  output=$("$@" 2>&1)
  status=$?
  set -e
  if [ "$status" -eq 0 ]; then
    echo "FAIL: ${name}: expected failure" >&2
    exit 1
  fi
  if ! printf '%s\n' "$output" | grep -Fq -- "$expected"; then
    echo "FAIL: ${name}: output did not contain: ${expected}" >&2
    printf '%s\n' "$output" >&2
    exit 1
  fi
  tests=$((tests + 1))
  echo "ok - ${name}"
}

expect_fail_in_dir() {
  local name=$1 dir=$2 expected=$3
  shift 3
  local output status
  set +e
  output=$(cd "$dir" && "$@" 2>&1)
  status=$?
  set -e
  if [ "$status" -eq 0 ]; then
    echo "FAIL: ${name}: expected failure" >&2
    exit 1
  fi
  if ! printf '%s\n' "$output" | grep -Fq -- "$expected"; then
    echo "FAIL: ${name}: output did not contain: ${expected}" >&2
    printf '%s\n' "$output" >&2
    exit 1
  fi
  tests=$((tests + 1))
  echo "ok - ${name}"
}

expect_ok_in_dir() {
  local name=$1 dir=$2
  shift 2
  local output status
  set +e
  output=$(cd "$dir" && "$@" 2>&1)
  status=$?
  set -e
  if [ "$status" -ne 0 ]; then
    echo "FAIL: ${name}: command failed" >&2
    printf '%s\n' "$output" >&2
    exit 1
  fi
  tests=$((tests + 1))
  echo "ok - ${name}"
}

# Filename and built image name validation.
make_checkout "$tmp_root/bad-dot"
cp "$tmp_root/bad-dot/images/hello.nix" "$tmp_root/bad-dot/images/bad.name.nix"
git -C "$tmp_root/bad-dot" add images/bad.name.nix
commit_dir "$tmp_root/bad-dot" "add bad dot name"
expect_fail "reject filename with dot" "must match [a-z0-9]+(-[a-z0-9]+)*" \
  nix eval --raw "$tmp_root/bad-dot#checks.x86_64-linux.image-names"

make_checkout "$tmp_root/bad-hyphen"
cp "$tmp_root/bad-hyphen/images/hello.nix" "$tmp_root/bad-hyphen/images/bad--name.nix"
git -C "$tmp_root/bad-hyphen" add images/bad--name.nix
commit_dir "$tmp_root/bad-hyphen" "add bad double hyphen"
expect_fail "reject filename with consecutive hyphens" "must match [a-z0-9]+(-[a-z0-9]+)*" \
  nix eval --raw "$tmp_root/bad-hyphen#checks.x86_64-linux.image-names"

make_checkout "$tmp_root/bad-name"
sed -i 's/name = imageRepository;/name = "ghcr.io\/oojhome\/wrong-public";/' "$tmp_root/bad-name/images/hello.nix"
git -C "$tmp_root/bad-name" add images/hello.nix
commit_dir "$tmp_root/bad-name" "change image name"
expect_fail "reject mismatched built image name" "expected image name" \
  nix eval --raw "$tmp_root/bad-name#checks.x86_64-linux.image-names"

# Untracked image detection and validate wrapper scope.
make_checkout "$tmp_root/untracked"
cp "$tmp_root/untracked/images/hello.nix" "$tmp_root/untracked/images/untracked.nix"
mkdir -p "$tmp_root/not-a-repo"

mkdir -p "$tmp_root/other-repo"
git -C "$tmp_root/other-repo" init -q
printf 'other repo\n' > "$tmp_root/other-repo/README.md"
git -C "$tmp_root/other-repo" add README.md
commit_dir "$tmp_root/other-repo" init

expect_fail_in_dir "standalone validates script checkout from unrelated cwd" "$tmp_root/not-a-repo" \
  "not visible to Nix flakes" \
  bash "$tmp_root/untracked/scripts/validate.sh"

expect_fail_in_dir "validate app rejects non-git cwd" "$tmp_root/not-a-repo" \
  "not inside a git checkout" \
  nix run "$repo_root#validate"

expect_fail_in_dir "validate app rejects unrelated git checkout" "$tmp_root/other-repo" \
  "not a containers checkout" \
  nix run "$repo_root#validate"

expect_fail_in_dir "validate app checks explicit checkout path" "$tmp_root/not-a-repo" \
  "not visible to Nix flakes" \
  nix run "$repo_root#validate" -- "$tmp_root/untracked"

expect_fail_in_dir "validate app resolves checkout from subdirectory" "$tmp_root/untracked/images" \
  "not visible to Nix flakes" \
  nix run "$tmp_root/untracked#validate"

make_checkout "$tmp_root/clean"
mkdir -p "$tmp_root/caller-repo/images"
git -C "$tmp_root/caller-repo" init -q
cp "$tmp_root/clean/images/hello.nix" "$tmp_root/caller-repo/images/untracked.nix"
fake_nix="$tmp_root/fake-nix"
mkdir -p "$fake_nix"
cat > "$fake_nix/nix" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" > "$FAKE_NIX_LOG"
FAKE
chmod +x "$fake_nix/nix"
expect_ok_in_dir "standalone ignores unrelated cwd" "$tmp_root/caller-repo" \
  env PATH="$fake_nix:$PATH" FAKE_NIX_LOG="$tmp_root/nix.log" \
  bash "$tmp_root/clean/scripts/validate.sh"
if ! grep -Fq "flake check" "$tmp_root/nix.log"; then
  echo "FAIL: standalone did not run nix flake check" >&2
  exit 1
fi

# Push-image guards and step summary.
fakebin="$tmp_root/fakebin"
mkdir -p "$fakebin"
cat > "$fakebin/skopeo" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail
cmd=$1
shift
case "$cmd" in
  login)
    cat >/dev/null
    ;;
  copy)
    digest_file=""
    while [ "$#" -gt 0 ]; do
      case "$1" in
        --digestfile)
          digest_file=$2
          shift 2
          ;;
        --authfile)
          shift 2
          ;;
        *)
          shift
          ;;
      esac
    done
    printf 'sha256:%s\n' "$(printf 'fake-manifest' | sha256sum | cut -d' ' -f1)" > "$digest_file"
    ;;
  inspect)
    printf 'fake-manifest'
    ;;
esac
FAKE
chmod +x "$fakebin/skopeo"
fake_digest="sha256:$(printf 'fake-manifest' | sha256sum | cut -d' ' -f1)"

make_tar() {
  local path=$1 repo=$2 tag=$3 dir
  dir=$(mktemp -d "$tmp_root/tar.XXXXXX")
  printf '[{"RepoTags":["%s:%s"]}]\n' "$repo" "$tag" > "$dir/manifest.json"
  tar -czf "$path" -C "$dir" manifest.json
  rm -rf "$dir"
}

valid_tar="$tmp_root/hello.tar.gz"
make_tar "$valid_tar" "ghcr.io/oojhome/hello-public" "embedded"

expect_fail "push-image rejects repository argument mismatch" "does not match expected" \
  env PATH="$fakebin:$PATH" GITHUB_TOKEN=test GITHUB_ACTOR=test GITHUB_SHA=0123456789abcdef \
  bash "$repo_root/scripts/push-image.sh" hello "$valid_tar" "ghcr.io/oojhome/wrong-public"

wrong_tar="$tmp_root/wrong.tar.gz"
make_tar "$wrong_tar" "ghcr.io/oojhome/other-public" "embedded"
expect_fail "push-image rejects tarball repository mismatch" "tarball image ghcr.io/oojhome/other-public:embedded does not match expected repository" \
  env PATH="$fakebin:$PATH" GITHUB_TOKEN=test GITHUB_ACTOR=test GITHUB_SHA=0123456789abcdef \
  bash "$repo_root/scripts/push-image.sh" hello "$wrong_tar" "ghcr.io/oojhome/hello-public"

summary="$tmp_root/summary.md"
if ! output=$(env PATH="$fakebin:$PATH" GITHUB_TOKEN=test GITHUB_ACTOR=test GITHUB_SHA=0123456789abcdef \
  GITHUB_STEP_SUMMARY="$summary" \
  bash "$repo_root/scripts/push-image.sh" hello "$valid_tar" "ghcr.io/oojhome/hello-public" 2>&1); then
  echo "FAIL: push-image success path failed" >&2
  printf '%s\n' "$output" >&2
  exit 1
fi
if ! grep -Fq -- "ghcr.io/oojhome/hello-public:latest@${fake_digest}" "$summary"; then
  echo "FAIL: step summary missing latest pin" >&2
  cat "$summary" >&2
  exit 1
fi
if ! grep -Fq -- "ghcr.io/oojhome/hello-public:sha-0123456@${fake_digest}" "$summary"; then
  echo "FAIL: step summary missing sha pin" >&2
  cat "$summary" >&2
  exit 1
fi
if ! printf '%s\n' "$output" | grep -Fq -- "Pushed ghcr.io/oojhome/hello-public@${fake_digest}"; then
  echo "FAIL: push output missing digest line" >&2
  printf '%s\n' "$output" >&2
  exit 1
fi
tests=$((tests + 1))
echo "ok - push-image summary contains full pins and log line"

echo "all ${tests} tests passed"
