# containers

Nix definitions for `oojhome` OCI images. Images are built in GitHub Actions and pushed to GHCR; deployed manifests live in [`oojhome/k8s`](https://github.com/oojhome/k8s).

## Images

- `hello`: minimal Python HTTP server used to verify the image, GHCR, and Flux pipeline.

## Adding an image

Add `images/<name>.nix`, where `<name>` matches `[a-z0-9]+(-[a-z0-9]+)*` exactly: lowercase letters and digits separated by single hyphens, with no dots, leading or trailing hyphens, or consecutive hyphens. Every `images/*.nix` file is auto-discovered, built, and pushed on `main`; there is no allowlist. Nix flakes only see files tracked by git, so `git add` a new image file before building or validating; `nix run .#validate` fails with a reminder if untracked `images/*.nix` files are present in the current repo. Each image file receives `{ pkgs, imageName, imageRepository }`:

- `imageName` is the short filename stem, for example `hello`.
- `imageRepository` is the full repository, derived as `ghcr.io/oojhome/<name>-public`.

Use `imageRepository` as the `name` argument to `dockerTools.buildImage`. The flake validates that the built image name matches the filename (`checks.image-names`) and exposes the image as package `.<name>`. There is no default package. On pushes to `main` and manual `workflow_dispatch` runs on `main`, CI builds and pushes:

```text
ghcr.io/oojhome/<name>-public:sha-<short-sha>
ghcr.io/oojhome/<name>-public:latest
```

`<short-sha>` is the first 7 characters of the commit SHA. Pull request runs build only and never push. The workflow prints `ghcr.io/oojhome/<name>-public@sha256:...` in the job log and full pin strings such as `ghcr.io/oojhome/<name>-public:latest@sha256:...` and `ghcr.io/oojhome/<name>-public:sha-<short-sha>@sha256:...` in the step summary; pin `:latest@sha256:...` in the `oojhome/k8s` Deployment so Renovate can track new digests.

GHCR creates new packages private by default, even when the repository name ends in `-public`; the suffix does not change visibility. After the first push, set the package visibility to public in GitHub (package settings -> Danger Zone -> Change visibility -> Public) so k3s can pull it without credentials. Verify anonymous pulls with:

```sh
skopeo inspect --no-creds docker://ghcr.io/oojhome/<name>-public:latest >/dev/null
```

The build job requests `packages: write` even on pull requests because build and push share one job; PR runs skip the push step.

## Local build

```sh
nix build .#hello
```

This creates or updates the `./result` symlink to the image tarball. The tarball's embedded image tag is derived from the Nix output hash, not `latest`; tags are assigned by the push script and workflow. Use `--no-link --print-out-paths` to get a tarball path without relying on a stale `result` symlink:

```sh
tar=$(nix build .#hello --no-link --print-out-paths)
```

## Validation

```sh
nix flake check
nix run .#validate
nix run .#test -- "$PWD"
```

`nix flake check` validates image names, runs `shellcheck` on `scripts/*.sh`, and builds every image through the `checks.images` check. `nix run .#validate` checks the resolved checkout for untracked `images/*.nix` files before running `nix flake check` there. It resolves the checkout from the current git toplevel when invoked inside the containers checkout, and accepts an explicit checkout path from anywhere:

```sh
nix run /path/to/containers#validate -- /path/to/checkout
```

When invoked from `/tmp` or another git checkout that is not a containers checkout without an explicit path, it exits with a usage error instead of validating the wrong directory. `scripts/validate.sh` resolves its own checkout from the script location, so it works standalone from any cwd and also accepts an optional checkout path: `scripts/validate.sh [checkout-path]`.

`nix run .#test -- "$PWD"` runs the automated guard tests for filename validation, untracked image detection, and `push-image` repository and summary checks. CI runs both `nix run .#validate` and the guard tests. Run `nix develop` for a shell with `shellcheck` and `skopeo`.

## Pushing

Commit your changes first so the 7-character `GITHUB_SHA` tag matches the built content, then:

```sh
tar=$(nix build .#<name> --no-link --print-out-paths)
repository=$(nix eval --raw .#packages.x86_64-linux.<name>.imageName)
GITHUB_TOKEN=... GITHUB_ACTOR=... GITHUB_SHA=$(git rev-parse HEAD) \
  nix run .#push-image -- <name> "$tar" "$repository"
```

`GITHUB_TOKEN` needs `write:packages` (the workflow uses `GITHUB_TOKEN` with `packages: write`). `GITHUB_SHA` supplies the first 7 characters for the `sha-<short>` tag. The script validates that `<repository>` matches `ghcr.io/oojhome/<image>-public` and that the tarball's embedded image repository matches it, pushes `:sha-<short>` and `:latest`, verifies both tags resolve to the same digest, removes temporary files, and writes the digest to `$GITHUB_STEP_SUMMARY` when set.
