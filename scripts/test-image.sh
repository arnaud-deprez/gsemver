#!/usr/bin/env bash
# Smoke tests the container images of a snapshot release (make test-release).
# usage: scripts/test-image.sh [goreleaser dist directory]
set -euo pipefail

artifacts="${1:-build/dist}/artifacts.json"
failed=0

# check <name> <actual> <expected>
check() {
  if [ "$2" = "$3" ]; then
    echo "  ok   $1"
  else
    echo "  FAIL $1: expected [$3], got [$2]"
    failed=1
  fi
}

# Creates a repository with a release followed by a feature, owned by another user
# than the one running gsemver, as it often happens with a mounted volume in CI.
bump_script='set -e
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
git init -q -b main /tmp/repo
cd /tmp/repo
git commit -q --allow-empty -m "feat: first"
git tag -a v1.0.0 -m v1.0.0
git commit -q --allow-empty -m "feat: second"
chown -R 1234:1234 /tmp/repo
gsemver bump'

if [ ! -f "$artifacts" ]; then
  echo "$artifacts not found, run 'make test-release' first" >&2
  exit 1
fi

images=$(jq -r '.[] | select(.type == "Docker Image") | "\(.name) \(.extra.Platforms[0])"' "$artifacts")
if [ -z "$images" ]; then
  echo "No container image found in $artifacts, run 'make test-release' first" >&2
  exit 1
fi

while read -r image platform; do
  echo "== $image ($platform)"
  binary=$(jq -r --arg arch "${platform#linux/}" \
    '.[] | select(.type == "Binary" and .goos == "linux" and .goarch == $arch) | .path' "$artifacts")
  run=(docker run --rm --platform "$platform" "$image" sh -c)

  # No entrypoint, so that CI runners can start a shell in the image
  check "starts without entrypoint" \
    "$(docker image inspect "$image" --format '{{json .Config.Entrypoint}} {{json .Config.Cmd}}')" \
    'null ["gsemver"]'
  check "ships the released binary" \
    "$("${run[@]}" 'sha256sum /usr/local/bin/gsemver' 2>&1 | cut -d' ' -f1)" \
    "$(shasum -a 256 "$binary" | cut -d' ' -f1)"
  check "is linked to its source repository" \
    "$(docker image inspect "$image" --format '{{index .Config.Labels "org.opencontainers.image.source"}}')" \
    'https://github.com/arnaud-deprez/gsemver'
  check "bumps the version of a repository owned by another user" \
    "$("${run[@]}" "$bump_script" 2>&1)" \
    '1.1.0'
done <<<"$images"

exit "$failed"
