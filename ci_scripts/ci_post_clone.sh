#!/bin/sh

source ci_common.sh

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
