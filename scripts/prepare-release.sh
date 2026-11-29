#!/usr/bin/env bash
# Prepares a manual release of the pipeline.
# usage: scripts/prepare-release.sh [vX.Y.Z]
#
# Without a version, nothing changes: gsemver computes it. Otherwise, it checks
# out what has to be released and exports RELEASE_TAG and RELEASE_ARGS to the
# next steps through GITHUB_ENV.
#
# Expects GITHUB_REF_NAME, GITHUB_REF_TYPE, GITHUB_ENV and an authenticated gh.
set -euo pipefail

version_pattern='^v[0-9]+\.[0-9]+\.[0-9]+$'

fail() {
  echo "::error::$*" >&2
  exit 1
}

# The whole script is read before running, because the checkout below may remove it
main() {
  local version=$1 releases commit highest

  if [ "$GITHUB_REF_TYPE" != branch ] || ! [[ $GITHUB_REF_NAME =~ ^(main|release/.*)$ ]]; then
    fail "releases are only run from main or a release/* branch, not from $GITHUB_REF_NAME"
  fi
  if [ -z "$version" ]; then
    echo "No version given, gsemver will compute it"
    return
  fi
  [[ $version =~ $version_pattern ]] || fail "'$version' does not match vX.Y.Z"

  releases=$(gh release list --limit 1000 --json tagName --jq '.[].tagName')
  if grep -qxF "$version" <<<"$releases"; then
    fail "$version is already released"
  fi

  git fetch --quiet --tags --force origin
  # Highest version once this one is released
  highest=$({ git tag --list | grep -E "$version_pattern" || true; echo "$version"; } | sort -V | tail -n 1)

  # GoReleaser only moves the latest image tag on the main branch, so the highest
  # version is released from main and any other one from main from a detached HEAD.
  if commit=$(git rev-parse --verify --quiet "refs/tags/$version^{commit}"); then
    echo "Releasing the existing tag $version ($commit)"
    if [ "$version" = "$highest" ] && git merge-base --is-ancestor "$commit" origin/main; then
      git checkout --quiet -B main "$commit"
    else
      git checkout --quiet --detach "$commit"
    fi
  else
    commit=$(git rev-parse HEAD)
    echo "Releasing $version from $GITHUB_REF_NAME ($commit)"
    if [ "$GITHUB_REF_NAME" = main ] && [ "$version" != "$highest" ]; then
      git checkout --quiet --detach
    fi
  fi

  {
    echo "RELEASE_TAG=$version"
    echo "RELEASE_ARGS=VERSION=${version#v} GIT_COMMIT=$commit"
  } >>"$GITHUB_ENV"
}

main "${1:-}"
