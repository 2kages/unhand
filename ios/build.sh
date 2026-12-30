#!/bin/sh
# Builds the Rust core and an unsigned archive of the app: build/PhoneConnector.xcarchive. What you add goes to xcodebuild:
#
#   ./build.sh                                                      unsigned, to see whether it builds
#   ./build.sh CODE_SIGNING_ALLOWED=YES -allowProvisioningUpdates   signed by DEVELOPMENT_TEAM in Config.local.xcconfig
set -e
cd "$(dirname "$0")"
IPHONEOS_DEPLOYMENT_TARGET=26.0 cargo build --release --lib --manifest-path core/Cargo.toml --target aarch64-apple-ios
xcodegen generate --quiet
rm -rf build/PhoneConnector.xcarchive
xcodebuild archive -quiet -project PhoneConnector.xcodeproj -scheme PhoneConnector -destination generic/platform=iOS \
  -derivedDataPath build -archivePath build/PhoneConnector.xcarchive CODE_SIGNING_ALLOWED=NO "$@"
