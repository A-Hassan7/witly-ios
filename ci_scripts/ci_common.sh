#!/bin/sh

# Return on failures
# Fail when expanding unset variables
# Trace each command before executing it
set -eEu

install_xcode_cloud_brew_dependencies () {
    brew update
    # Homebrew refuses to install from third-party taps until they're explicitly
    # trusted — tap + trust getsentry/tools before installing sentry-cli from it.
    brew tap getsentry/tools
    brew trust getsentry/tools
    brew install xcodegen pkl getsentry/tools/sentry-cli
}

# Xcode Cloud only builds the project that its workflow names, so this writes the Witly Dev variant over ElementX.xcodeproj.
# Run it from the project root. Don't commit the project it generates.
configure_witly_dev() {
    pkl eval -o Components/Secrets/Secrets.swift Components/Secrets/Secrets.pkl
    
    sed 's/^name: WitlyDev$/name: ElementX/' witly-dev.yml > witly-dev-cloud.yml
    WITLY_TEAM_ID="${CI_TEAM_ID:-${WITLY_TEAM_ID:-}}" xcodegen --spec witly-dev-cloud.yml
    rm witly-dev-cloud.yml
}

setup_github_actions_environment() {
    xcode_select_for_github_actions
    
    unset HOMEBREW_NO_INSTALL_FROM_API
    export HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1
    
    brew update && brew install xcodegen swiftlint git-lfs pkl
    install_pinned_swiftformat
}

# Homebrew only offers the latest version, and 0.64 added rules that this code base isn't formatted for.
install_pinned_swiftformat() {
    local version="0.63.0"
    local checksum="28c7802e11fa5ae113d903066439c6bb1be20a8ac1ad9709c42616a7e273fb0f"
    local directory="$RUNNER_TEMP/swiftformat-$version"
    
    mkdir -p "$directory"
    curl -fsSL --retry 3 -o "$directory/swiftformat.zip" "https://github.com/nicklockwood/SwiftFormat/releases/download/$version/swiftformat.zip"
    echo "$checksum  $directory/swiftformat.zip" | shasum -a 256 -c -
    unzip -qo "$directory/swiftformat.zip" -d "$directory"
    chmod +x "$directory/swiftformat"
    
    # Comes before the runner's preinstalled Homebrew version in the steps that follow.
    echo "$directory" >> "$GITHUB_PATH"
}

setup_github_actions_translations_environment() {
    xcode_select_for_github_actions
    
    unset HOMEBREW_NO_INSTALL_FROM_API
    export HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1

    brew update && brew install swiftgen mint localazy/tools/localazy

    mint install Asana/locheck
}

xcode_select_for_github_actions() {
    # We need to select it globally for our custom tools to use the same Xcode version.
    sudo xcode-select -s /Applications/Xcode_26.5.0.app
}

generate_what_to_test_notes() {
    if [[ -d "$CI_APP_STORE_SIGNED_APP_PATH" ]]; then
        TESTFLIGHT_DIR_PATH=TestFlight
        TESTFLIGHT_NOTES_FILE_NAME=WhatToTest.en-US.txt
        
        LATEST_TAG=""
        if [ "$CI_WORKFLOW" = "Release" ]; then
            # Use -v to invert grep, searching for non-nightlies
            LATEST_TAG=$(git tag --sort=-creatordate | grep -v 'nightly' | head -n1)
        elif [ "$CI_WORKFLOW" = "Nightly" ]; then
            LATEST_TAG=$(git tag --sort=-creatordate | grep 'nightly' | head -n1)
        fi

        if [[ -z "$LATEST_TAG" ]]; then
            echo "generate_what_to_test_notes: Failed fetching previous tag"
            return 0 # Continue even though this failed
        fi

        echo "generate_what_to_test_notes: latest tag is $LATEST_TAG"

        mkdir $TESTFLIGHT_DIR_PATH

        NOTES="$(git log --pretty='- %an: %s' "$LATEST_TAG"..HEAD)"

        echo "generate_what_to_test_notes: Generated notes:\n"$NOTES""

        echo "$NOTES" > $TESTFLIGHT_DIR_PATH/$TESTFLIGHT_NOTES_FILE_NAME
    fi
}

fetch_unshallow_repository() {
    # Xcode Cloud shallow clones the repo. We need to deepen it to fetch tags, commit history and be able to rebase main on develop at the end of releases.
    git fetch --unshallow --quiet
}
