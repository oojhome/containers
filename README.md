# containers

Nix definitions for `oojhome` OCI images. Images are built in GitHub Actions and pushed to GHCR; deployed manifests live in [`oojhome/k8s`](https://github.com/oojhome/k8s).

## Images

- `hello`: minimal Python HTTP server used to verify the image, GHCR, and Flux pipeline.

## Adding an image

Add `images/<name>.nix` returning a `dockerTools` image named `ghcr.io/oojhome/<name>-public`. The flake auto-discovers it as package `.<name>`, and CI builds and pushes it on `main` as:

```text
ghcr.io/oojhome/<name>-public:sha-<short-sha>
ghcr.io/oojhome/<name>-public:latest
```

The workflow prints the digest in the job log and step summary. Pin `:latest@sha256:...` in the `oojhome/k8s` Deployment so Renovate can track new digests; the package must stay public so k3s can pull it without credentials.

## Local build

```sh
nix build .#hello
```

Run `nix develop` for `skopeo` and `shellcheck`.
