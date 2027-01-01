# containers

Nix definitions for `oojhome` OCI images. Images are built in GitHub Actions and pushed to GHCR; deployed manifests live in [`oojhome/k8s`](https://github.com/oojhome/k8s).

## Images

- `hello`: minimal Python HTTP server used to verify the image, GHCR, and Flux pipeline.

## Adding an image

Add `images/<name>.nix` taking `{ pkgs, imageName, imageRepository }` and returning a `dockerTools` image named `imageRepository`. The flake derives `imageRepository` as `ghcr.io/oojhome/<name>-public` from the filename, checks that the built image name matches it, and exposes the image as package `.<name>`. There is no default package. CI builds and pushes it on `main` as:

```text
ghcr.io/oojhome/<name>-public:sha-<short-sha>
ghcr.io/oojhome/<name>-public:latest
```

The workflow prints the digest in the job log and step summary. Pin `:latest@sha256:...` in the `oojhome/k8s` Deployment so Renovate can track new digests; the package must stay public so k3s can pull it without credentials.

## Local build

```sh
nix build .#hello
```

## Validation

```sh
nix flake check
nix run .#validate
```

`nix run .#validate` runs `shellcheck` on `scripts/*.sh` and then `nix flake check`. Run `nix develop` for a shell with `shellcheck` and `skopeo`.

## Pushing

```sh
GITHUB_TOKEN=... GITHUB_ACTOR=... GITHUB_SHA=... \
  nix run .#push-image -- <image> <tarball> <repository>
```

The repository is exposed as `nix eval --raw .#imageRepositories.x86_64-linux.<image>`. `push-image` pushes `:sha-<short>` and `:latest`, verifies both tags resolve to the same digest, removes temporary files, and writes the digest to `$GITHUB_STEP_SUMMARY` when set.
