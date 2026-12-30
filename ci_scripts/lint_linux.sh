#!/usr/bin/env bash

# Runs SwiftLint and SwiftFormat on a Linux CI runner, with the rules the Xcode build uses.
# Keep the SwiftFormat version the same as install_pinned_swiftformat in ci_common.sh.
set -euo pipefail

SWIFTLINT_VERSION="0.65.1"
SWIFTLINT_CHECKSUM="caeed6f4a679c35539ffaf124f6c4ab4a8416917f7d8796279dc52b74026059d"
SWIFTFORMAT_VERSION="0.64.8"
SWIFTFORMAT_CHECKSUM="948ceac1e546861725c884027d67af936ceeea0e28ef52d269893e625559ce32"

tools="$(mktemp -d)"
trap 'rm -rf "$tools"' EXIT

download() { # url checksum
    curl -fsSL --retry 3 -o "$tools/download.zip" "$1"
    echo "$2  $tools/download.zip" | sha256sum -c - >/dev/null
    unzip -qo "$tools/download.zip" -d "$tools"
}

download "https://github.com/realm/SwiftLint/releases/download/$SWIFTLINT_VERSION/swiftlint_linux_amd64.zip" "$SWIFTLINT_CHECKSUM"
download "https://github.com/nicklockwood/SwiftFormat/releases/download/$SWIFTFORMAT_VERSION/swiftformat_linux.zip" "$SWIFTFORMAT_CHECKSUM"

# Run both even if the first fails, so that one run reports everything.
status=0
"$tools/swiftlint-static" lint --quiet --reporter github-actions-logging || status=1
"$tools/swiftformat_linux" --lint . || status=1
exit "$status"
