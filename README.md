# containers

Nix definitions for `oojhome` OCI images. Images are built in GitHub Actions and pushed to GHCR; deployed manifests live in [`oojhome/k8s`](https://github.com/oojhome/k8s).

## Images

- `hello` — minimal Python HTTP server used to verify the image → GHCR → Flux pipeline.

## Local build

```sh
nix build .#hello
```

On pushes to `main`, `.github/workflows/build.yml` pushes `ghcr.io/oojhome/hello-public:sha-<short>` and prints the digest to pin in `k8s`. The package is public so k3s nodes can pull it without credentials.
