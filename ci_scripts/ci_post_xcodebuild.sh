#!/bin/sh

source ci_common.sh

# Everything below is for an archive. Xcode Cloud also runs this script after tests, which have no archive or dSYMs.
if [ "${CI_XCODEBUILD_ACTION:-archive}" != "archive" ]; then
    exit 0
fi

# Move to the project root
cd ..

# What was signed can differ from what the project asks for. Without this, a build without push looks like any other.
if [ "${CI_BUNDLE_ID:-}" = "uk.agchat.witly.dev" ]; then
    python3 ci_scripts/check_push.py --archive "$CI_ARCHIVE_PATH"
fi

# Xcode Cloud shallow clones the repo. We need to deepen it to fetch tags, commit history and be able to rebase main on develop at the end of releases.
fetch_unshallow_repository

# Upload dsyms no matter the workflow
# Perform this step before releasing to github in case it fails.
swift run -q tools ci upload-dsyms --dsym-path "$CI_ARCHIVE_PATH/dSYMs"
# Rust panics are reported to their own project and need the dSYMs there to be symbolicated.
swift run -q tools ci upload-dsyms --dsym-path "$CI_ARCHIVE_PATH/dSYMs" --project-slug matrix-rust-sdk

generate_what_to_test_notes

if [ "$CI_WORKFLOW" = "Release" ]; then
    swift run -q tools ci release-to-github
elif [ "$CI_WORKFLOW" = "Nightly" ]; then
    swift run -q tools ci tag-nightly --build-number "$CI_BUILD_NUMBER"
fi
