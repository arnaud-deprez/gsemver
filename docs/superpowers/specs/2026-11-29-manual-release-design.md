# Manual release with a chosen version

## Intent

Maintainers should be able to run the pipeline by hand and choose the version to
release, including a version `gsemver` would not compute, such as `v1.0.0`.

## Behaviour

`workflow_dispatch` on `main` or a `release/*` branch, with an optional
`version` input:

| `version` | Result |
| --- | --- |
| Empty | `gsemver` computes it, as on a push |
| New `vX.Y.Z` | Releases the head of the selected branch with that version |
| Existing tag without a release | Releases that tag; the remote tag is unchanged |

- Any other format, or a version that already has a release, is rejected.
- Build, image and integration tests run before anything is published.
- `latest` moves only for the highest version, from `main`. An existing tag must
  also be part of `main`.
- GitHub creates new tags on the commit that was built.
- An existing tag runs the `make` targets of its own commit, so it needs the
  `test-image` target (`v0.13.0` or later).

## Approaches

| Approach | Trade-off |
| --- | --- |
| Manual trigger in the existing workflow (**chosen**) | One pipeline for every release. |
| Separate release workflow | Duplicates the build and test steps. |
| Trigger on pushed tags | The tag must already contain the trigger, and no version can be typed. |

## Design

- `scripts/prepare-release.sh <version>`: validates the version, checks out what
  has to be released, and exports `RELEASE_TAG` and `RELEASE_ARGS` through
  `GITHUB_ENV`. `latest` is controlled by being on the `main` branch or on a
  detached `HEAD`, so the GoReleaser configuration of older tags still applies.
- The release step deletes the local tag, if any, then runs `make release` with
  the chosen version.
- `.goreleaser.yml`: `release.target_commitish`.
