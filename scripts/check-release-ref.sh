#!/usr/bin/env bash
# Decides whether the ref a Pages run was started from may be published.
#
# pages.yml calls this before it builds anything. It exits 1, so that the run never reaches the
# deploy, when either holds:
#   - the ref is not a tag of the form 202612.21.163000.web (a manual run started from a branch,
#     or from a tag of another form, publishes nothing)
#   - the tagged commit is not in origin/main (what was never merged is not published)
# It changes nothing, so it can be run any number of times.
#
# Usage (in the workflow, after a checkout with fetch-depth: 0):
#   bash scripts/check-release-ref.sh
# Reads GITHUB_REF_TYPE ("tag" or "branch"), GITHUB_REF_NAME and GITHUB_SHA, which GitHub
# Actions sets. To try it by hand, pass the three and run it inside the repository.
set -euo pipefail

: "${GITHUB_REF_TYPE:?GITHUB_REF_TYPE is required}"
: "${GITHUB_REF_NAME:?GITHUB_REF_NAME is required}"
: "${GITHUB_SHA:?GITHUB_SHA is required}"

if [[ "$GITHUB_REF_TYPE" != "tag" || ! "$GITHUB_REF_NAME" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.web$ ]]; then
    echo "::error::Only a tag ending in .web (for example 202612.21.163000.web) is published. This run is on the ${GITHUB_REF_TYPE} ${GITHUB_REF_NAME}"
    exit 1
fi

# A checkout of a tag can leave origin/main missing or behind, so it is fetched again.
git fetch --no-tags origin +refs/heads/main:refs/remotes/origin/main

if ! git merge-base --is-ancestor "$GITHUB_SHA" origin/main; then
    echo "::error::The commit ${GITHUB_SHA} of the tag ${GITHUB_REF_NAME} is not in origin/main, so it is not published"
    exit 1
fi

echo "The tag ${GITHUB_REF_NAME} (${GITHUB_SHA}) is in origin/main"
