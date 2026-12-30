#!/bin/sh
# Builds the app and sends it to TestFlight, which brings it to the phones: nothing here connects to one.
# This Mac holds no key to sign with, ship.mjs has it done elsewhere: programs here use the keys they find to put apps of
# their own on a phone. Xcode would look for phones by itself, so it runs in cage.sb.
set -e
cd "$(dirname "$0")"
IPHONEOS_DEPLOYMENT_TARGET=26.0 nice cargo build --release --lib --jobs 4 --manifest-path core/Cargo.toml --target aarch64-apple-ios
xcodegen generate --quiet
ARCHIVE=build/PhoneConnector.xcarchive RIGHTS=build/rights.plist
rm -rf $ARCHIVE
# -disable-sandbox: a cage can't hold another one, which Swift would put around its macros.
nice sandbox-exec -f cage.sb xcodebuild archive -quiet -project PhoneConnector.xcodeproj -scheme PhoneConnector \
  -destination generic/platform=iOS -derivedDataPath build -archivePath $ARCHIVE CURRENT_PROJECT_VERSION=$(date +%y%m%d.%H%M) \
  CODE_SIGNING_ALLOWED=NO OTHER_SWIFT_FLAGS='$(inherited) -disable-sandbox'
# Signed by nobody, only to say what each part wants to be allowed.
APP=$ARCHIVE/Products/Applications/PhoneConnector.app
for part in $APP/PlugIns/PhoneConnectorTunnel.appex $APP; do
  sed "s/\$(APP_ID)/$(plutil -extract CFBundleIdentifier raw $APP/Info.plist)/" Shared/PhoneConnector.entitlements > $RIGHTS
  codesign --force --sign - --entitlements $RIGHTS --generate-entitlement-der $part
done
node ship.mjs
