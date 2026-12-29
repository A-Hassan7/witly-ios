#!/bin/sh

source ci_common.sh

# Tests use the committed project, as on GitHub. The variants below are for builds that are sent to TestFlight:
# Witly Dev has other server addresses, which the unit tests don't expect.
case "${CI_XCODEBUILD_ACTION:-}" in
    build-for-testing|test-without-building) exit 0 ;;
esac

# Move to the project root
cd ..

install_xcode_cloud_brew_dependencies

if [ "$CI_WORKFLOW" = "Nightly" ]; then
    swift run tools ci configure-nightly --build-number $CI_BUILD_NUMBER
elif [ "$CI_BUNDLE_ID" = "uk.agchat.witly.dev" ]; then
    configure_witly_dev
else
    swift run tools ci configure-production
fi
