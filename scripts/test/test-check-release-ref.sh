#!/usr/bin/env bash
# Tests scripts/check-release-ref.sh.
#
# A bare repository standing in for origin and two clones of it are made in a temporary
# directory, so nothing here talks to GitHub.
#
# Usage: bash scripts/test/test-check-release-ref.sh
# Prints "ALL PASS" and exits 0 when every case passes, and exits 1 when any fails.
set -uo pipefail

script="$(cd "$(dirname "$0")/.." && pwd)/check-release-ref.sh"
work_dir=$(mktemp -d)

# Makes a clone of the stand-in origin that can commit without the caller's git configuration.
clone_origin() {
    git clone -q "$work_dir/origin.git" "$1" 2>/dev/null &&
        (
            cd "$1" &&
                git config user.email test@example.com &&
                git config user.name test &&
                git config commit.gpgsign false
        )
}

# A case run on a fixture that was not built would pass or fail for the wrong reason, so the
# whole test stops when any step of the setup fails.
git init -q --bare -b main "$work_dir/origin.git" &&
    clone_origin "$work_dir/repo" &&
    cd "$work_dir/repo" &&
    git commit -q --allow-empty -m first &&
    git push -q origin HEAD:main &&
    main_sha=$(git rev-parse HEAD) &&
    # A commit that never reached main.
    git switch -q -c feature &&
    git commit -q --allow-empty -m feature &&
    feature_sha=$(git rev-parse HEAD) &&
    git switch -q main ||
    {
        echo "FAIL could not build the fixture repositories"
        exit 1
    }

failed=0

# Runs the script as a run on the given ref would, and reports whether it exited as expected.
expect() {
    local want=$1 name=$2 ref_type=$3 ref_name=$4 sha=$5
    GITHUB_REF_TYPE=$ref_type GITHUB_REF_NAME=$ref_name GITHUB_SHA=$sha bash "$script" >/dev/null 2>&1
    local got=$?
    if [ "$got" = "$want" ]; then
        echo "PASS $name"
    else
        echo "FAIL $name (want exit $want, got $got)"
        failed=1
    fi
}

expect 0 ".web tag on a commit of main" tag 202612.21.163000.web "$main_sha"
expect 1 ".web tag on a commit that is not in main" tag 202612.21.163001.web "$feature_sha"
expect 1 "run on a branch" branch main "$main_sha"
expect 1 "run on a branch named like a .web tag" branch 202612.21.163000.web "$main_sha"
expect 1 "tag without a suffix" tag 202612.21.163000 "$main_sha"
expect 1 ".server tag" tag 202612.21.163000.server "$main_sha"
expect 1 "tag of another form" tag v1.0.0.web "$main_sha"
expect 1 "tag with text after .web" tag 202612.21.163000.webx "$main_sha"

# Moves main on origin through another clone, which leaves the first clone's origin/main behind,
# and prints the commit main now points at. Prints nothing when any step fails, so that the case
# using the result fails instead of passing on a commit the first clone already has.
advance_origin_main() {
    clone_origin "$work_dir/other" &&
        (
            cd "$work_dir/other" &&
                git commit -q --allow-empty -m newer &&
                git push -q origin HEAD:main &&
                git rev-parse HEAD
        )
}

expect 0 "commit of main that the local origin/main does not have yet" \
    tag 202612.21.163002.web "$(advance_origin_main)"

if [ "$failed" = 0 ]; then
    echo "ALL PASS"
fi
exit "$failed"
