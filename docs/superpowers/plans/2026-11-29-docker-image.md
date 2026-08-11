# Docker Image Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Publish a gsemver container image with every release, containing the binary GoReleaser builds.

**Architecture:** GoReleaser `dockers_v2` places each built binary at `<os>/<arch>/gsemver` in a temporary build context and runs `docker buildx` on the root `Dockerfile`. Snapshot builds load one image per platform; releases push a multi-platform image to GHCR.

**Tech Stack:** GoReleaser v2.20.3, Docker Buildx, Alpine, GitHub Actions.

**Spec:** [docs/superpowers/specs/2026-11-29-docker-image-design.md](../specs/2026-11-29-docker-image-design.md)

## Global Constraints

- Image `ghcr.io/arnaud-deprez/gsemver`, platforms `linux/amd64` and `linux/arm64`.
- Tags `vX.Y.Z`, plus `latest` for releases from `main` only.
- `CMD ["gsemver"]`, no `ENTRYPOINT`.
- Image contains `git` and `ca-certificates`; `safe.directory '*'` in the system git config.
- `make release` and `make test-release` stay the entry points.
- Nothing is pushed (git or registry) while implementing.

## Review Focus

- Mounted repository owned by another user: `gsemver bump` works (Task 1, smoke check).
- Remote over SSH: `bump` fails with `Cannot fetch tags`; the README says the image has no SSH client (Task 1 smoke check, Task 3).
- Release from a `release/*` branch: `latest` does not move (Task 1, tag check).
- Detached HEAD in CI without `GIT_BRANCH`: every README CI example sets it (Task 3).
- `make test-release` without Docker Buildx now fails: `CONTRIBUTING.md` says it is required (Task 3).

---

### Task 1: Image built by GoReleaser

**Files:**
- Modify: `Dockerfile`, `.goreleaser.yml`
- Test: `$SCRATCH/test-image.sh` (verification script, not committed)

**Interfaces:**
- Produces: images `ghcr.io/arnaud-deprez/gsemver:<tag>-<arch>` in snapshot mode.

- [ ] **Step 1: Set up a throwaway Buildx builder** (local only; any working `docker buildx` is fine)

```bash
mkdir -p $SCRATCH/docker/cli-plugins && ln -sf ~/.rd/bin/docker-buildx $SCRATCH/docker/cli-plugins/
export DOCKER_CONFIG=$SCRATCH/docker PATH="$HOME/.rd/bin:$PATH" DOCKER_HOST=unix:///var/run/docker.sock
docker buildx create --name gsemver-verify --driver docker-container --use --bootstrap
```

- [ ] **Step 2: Write the smoke test**

```sh
#!/bin/sh
# usage: test-image.sh <image> <goreleaser binary for the same platform>
set -eu
img=$1; bin=$2; fail=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected [$3] got [$2]"; fail=1; fi; }
run() { docker run --rm "$img" sh -c "$1" 2>&1 || true; }

check "no entrypoint, CMD gsemver" "$(docker image inspect "$img" --format '{{json .Config.Entrypoint}} {{json .Config.Cmd}}')" 'null ["gsemver"]'
check "ships the goreleaser binary" "$(run 'sha256sum /usr/local/bin/gsemver' | cut -d' ' -f1)" "$(shasum -a 256 "$bin" | cut -d' ' -f1)"
check "source label" "$(docker image inspect "$img" --format '{{index .Config.Labels "org.opencontainers.image.source"}}')" 'https://github.com/arnaud-deprez/gsemver'

repo='export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
git init -q -b main /tmp/r && cd /tmp/r && git commit -q --allow-empty -m "feat: a" && git tag -a v1.0.0 -m v1.0.0 && git commit -q --allow-empty -m "feat: b"'
check "bumps a repo owned by another user" "$(run "$repo && chown -R 1234:1234 /tmp/r && gsemver bump")" '1.1.0'
check "SSH remote cannot be fetched" "$(run "$repo && git remote add origin git@example.invalid:a/b.git && gsemver bump" | grep -o 'Cannot fetch tags' | head -1)" 'Cannot fetch tags'
exit $fail
```

- [ ] **Step 3: Run it against the contributor's image and watch it fail**

Run: `docker buildx build --load -t gsemver:pr54 . && sh $SCRATCH/test-image.sh gsemver:pr54 /bin/ls`
Expected: FAIL on entrypoint, binary, label and ownership.

- [ ] **Step 4: Rewrite `Dockerfile`**

```dockerfile
FROM alpine:3.24
ARG TARGETPLATFORM
RUN apk add --no-cache ca-certificates git \
    && git config --system --add safe.directory '*'
COPY $TARGETPLATFORM/gsemver /usr/local/bin/gsemver
CMD ["gsemver"]
```

- [ ] **Step 5: Add `dockers_v2` to `.goreleaser.yml`**

One entry: `images`, `platforms` and `tags` as in Global Constraints; `latest` is the template `{{ if eq .Branch "main" }}latest{{ end }}` (GoReleaser drops empty tags). `labels`: `org.opencontainers.image.` + `title`, `description`, `source`, `version` (`{{ .Version }}`), `revision` (`{{ .FullCommit }}`), `created` (`{{ .Date }}`), `licenses` (from `LICENSE`).

- [ ] **Step 6: Build and run the smoke test on both platforms**

Run: `make test-release`, then `sh $SCRATCH/test-image.sh ghcr.io/arnaud-deprez/gsemver:<tag>-<arch> build/dist/gsemver_linux_<arch>*/gsemver` for `arm64` and `amd64`.
Expected: every line `ok`; `docker images` shows no `latest-*` tag (branch is not `main`).

- [ ] **Step 7: Check `latest` on `main`**

Run `goreleaser release --snapshot --clean --skip=publish` in a scratch clone on a local `main` branch containing this change.
Expected: `latest-arm64` and `latest-amd64` are created.

- [ ] **Step 8: Commit** `feat: build and publish a container image with goreleaser`

### Task 2: CI publishes the image

**Files:**
- Modify: `.github/workflows/main.yml`

- [ ] **Step 1: Edit the workflow**
  - Job `build`: `permissions: { contents: write, packages: write }`.
  - Before `Build`: `docker/setup-qemu-action@v4`, `docker/setup-buildx-action@v4`.
  - Before `Release`: `docker/login-action@v4` (`registry: ghcr.io`, `username: ${{ github.actor }}`, `password: ${{ secrets.GITHUB_TOKEN }}`) with exactly the `if:` of `Release`.

- [ ] **Step 2: Verify**

Run: `go run github.com/rhysd/actionlint/cmd/actionlint@latest .github/workflows/main.yml`
Expected: no output, exit 0.

- [ ] **Step 3: Commit** `ci: publish the container image to ghcr`

### Task 3: Documentation

**Files:**
- Modify: `README.md` (under `### Installation`), `CONTRIBUTING.md`, `AGENTS.md` (Release commands)

- [ ] **Step 1: README `#### Container image`** with:
  - GitHub Actions: container job, `actions/checkout@v7` with `fetch-depth: 0`, `GIT_BRANCH: ${{ github.head_ref || github.ref_name }}`.
  - GitLab CI: `image:`, `GIT_DEPTH: 0`, `GIT_BRANCH: $CI_COMMIT_REF_NAME`.
  - `docker run --rm -v "$PWD:/repo" -w /repo <image> gsemver bump`.
  - Note: `gsemver` runs `git fetch --tags`, so the container needs access to the remote; the image has no SSH client.

- [ ] **Step 2: State in `CONTRIBUTING.md` and `AGENTS.md`** that `make test-release` needs Docker with Buildx.

- [ ] **Step 3: Verify** the `docker run` example, against the local snapshot image, in a temporary repository.
Expected: prints a version.

- [ ] **Step 4: Commit** `docs: document the container image`

### Final check

- [ ] `make test-style test-coverage test-integration` passes.
- [ ] Remove the builder: `docker buildx rm gsemver-verify`.
