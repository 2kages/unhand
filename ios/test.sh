#!/bin/sh
# Runs the tests of the core and of the app. The app's need a simulator: ./test.sh "iPhone 17"
set -e
cd "$(dirname "$0")"
cargo test --manifest-path core/Cargo.toml
[ -n "$1" ] || exit 0
name=$1; shift
IPHONEOS_DEPLOYMENT_TARGET=26.0 cargo build --release --lib --manifest-path core/Cargo.toml --target aarch64-apple-ios-sim
xcodegen generate --quiet
xcodebuild test -quiet -project PhoneConnector.xcodeproj -scheme PhoneConnector -destination "platform=iOS Simulator,name=$name" \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO "$@"
