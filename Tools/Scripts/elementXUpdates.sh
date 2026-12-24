#!/bin/bash

# Keeps Witly up to date with Element X. See "Upstream-merge workflow" in PATCHES.md.
#
#   elementXUpdates.sh news             Update our copy of Element X's develop and list what's new. Doesn't touch Witly.
#   elementXUpdates.sh pick <commit>…   Put single Element X commits on a new branch from witly.
#   elementXUpdates.sh merge [commit]   Merge everything up to a commit (default: all of develop) on a new branch from witly.

set -eu

UPSTREAM_URL="https://github.com/element-hq/element-x-ios.git"

main() {
    cd "$(git rev-parse --show-toplevel)"
    
    case "${1:-}" in
        news) fetch; news ;;
        pick) shift; [ $# -gt 0 ] || usage; fetch; start_branch pick; git cherry-pick -x "$@" || explain_conflicts "cherry-pick" ;;
        merge) fetch; start_branch merge; git merge --no-ff --no-edit "${2:-upstream/develop}" || explain_conflicts "merge" ;;
        *) usage ;;
    esac
}

usage() {
    sed -n '3,7s/^# \{0,1\}//p' Tools/Scripts/elementXUpdates.sh
    exit 1
}

fetch() {
    git remote get-url upstream >/dev/null 2>&1 || git remote add upstream "$UPSTREAM_URL"
    # Element X's tags would bury our own.
    git fetch --quiet --no-tags upstream '+refs/heads/develop:refs/remotes/upstream/develop'
    git fetch --quiet origin '+refs/heads/develop:refs/remotes/origin/develop' '+refs/heads/witly:refs/remotes/origin/witly'
}

news() {
    local previous latest
    previous=$(git rev-parse --short=9 origin/develop)
    latest=$(git rev-parse --short=9 upstream/develop)
    
    if ! git merge-base --is-ancestor origin/develop upstream/develop; then
        echo "error: our develop has commits that Element X's doesn't, so it can't be updated. Nothing was changed." >&2
        exit 1
    fi
    
    echo "New in Element X since the last update ($previous..$latest):"
    git --no-pager log --no-merges --date=short --format='%h  %cd  %s' "$previous..$latest"
    echo
    echo "witly is missing $(git rev-list --count origin/witly..upstream/develop) Element X commits in total."
    
    # The LFS pre-push hook would look for snapshot images that were never downloaded. The fork already shares them.
    git push --quiet --no-verify origin 'refs/remotes/upstream/develop:refs/heads/develop'
}

start_branch() {
    if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
        echo "error: commit or stash your changes first." >&2
        exit 1
    fi
    git switch --no-track -c "element-x/$1-$(date +%Y-%m-%d-%H%M)" origin/witly
}

explain_conflicts() {
    echo
    echo "These files need resolving. Check each one against the seams in PATCHES.md:"
    git --no-pager diff --name-only --diff-filter=U
    echo "Then run: git $1 --continue. To give up: git $1 --abort."
    exit 1
}

main "$@"
