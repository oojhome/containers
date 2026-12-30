# containers

Nix definitions for `oojhome` OCI images. Images are built in GitHub Actions and pushed to GHCR; deployed manifests live in [`oojhome/k8s`](https://github.com/oojhome/k8s).

## Images

- `hello` — minimal Python HTTP server used to verify the image → GHCR → Flux pipeline.

## Local build

```sh
nix build .#hello
```

On pushes to `main`, `.github/workflows/build.yml` pushes `ghcr.io/oojhome/hello:sha-<short>` and prints the digest to pin in `k8s`.

The GHCR package must be set to **public** once (GitHub → Packages → `hello` → Package settings → Change visibility), otherwise k3s nodes cannot pull the image.
