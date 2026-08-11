# Docker image for CI/CD pipelines

Design for [PR #54](https://github.com/arnaud-deprez/gsemver/pull/54), closing
[issue #51](https://github.com/arnaud-deprez/gsemver/issues/51).

## Intent

CI users, such as GitLab pipelines, should be able to run gsemver from a
container image instead of downloading the binary in every job.

## Goals

- The image ships the exact binary GoReleaser builds for the release, with the
  same version, git commit, tree state and build date.
- Every release publishes the image.

## Non-goals

- Publishing to Docker Hub.
- Architectures other than `linux/amd64` and `linux/arm64`.
- Signing images.

## Constraints

- gsemver shells out to `git`, so the image must contain it.
- GoReleaser is pinned in the `Makefile` (v2.20.3).
- `make release` and `make test-release` stay the entry points.

## Approaches

| Approach | Trade-off |
| --- | --- |
| GoReleaser `dockers_v2` copies the built binary into the image (**chosen**) | One build configuration. Building images locally needs Docker Buildx. |
| Multi-stage Dockerfile receiving ldflags as build arguments | Works without GoReleaser, but duplicates the build configuration. |
| `ko` | No Dockerfile, but gsemver needs `git` in the image. |

## Design

- **`Dockerfile`**: a supported Alpine release with `git` and
  `ca-certificates`. It copies `$TARGETPLATFORM/gsemver`; no Go build stage.
  It adds `safe.directory '*'` to the system git config, so a mounted
  repository owned by another user is accepted.
- **Startup**: `CMD ["gsemver"]` and no `ENTRYPOINT`, so CI runners can start a
  shell in the image. Direct use is `docker run <image> gsemver bump`.
- **`.goreleaser.yml`**: publishes `ghcr.io/arnaud-deprez/gsemver` for
  `linux/amd64` and `linux/arm64`, tagged `vX.Y.Z`, plus `latest` for releases
  from `main` only. Images carry OCI labels, including the source repository.
- **`.github/workflows/main.yml`**: sets up QEMU and Buildx, logs in to GHCR
  only when releasing, and has permission to write packages. Pull request builds
  build the images without pushing.
- **`README.md`**: GitHub Actions, GitLab CI and `docker run` examples.

## Left to the builder

The Alpine version, the label set, and how Renovate keeps the base image
current.

## After the first release

GHCR may create the package as private. Check its visibility and make it public.
