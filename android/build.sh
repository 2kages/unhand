#!/bin/bash
# Build APK thẳng bằng Android SDK, không cần Gradle. Kết quả: .data/phone-connector.apk
set -euo pipefail
cd "$(dirname "$0")"
S=${ANDROID_HOME:-$HOME/Library/Android/sdk}; B=$S/build-tools/35.0.0; J=$S/platforms/android-35/android.jar
D=../.data; K=$D/release.jks; O=$(mktemp -d); trap 'rm -rf "$O"' EXIT
mkdir -p $D; chmod 700 $D
# Giữ khoá này: mất khoá thì phải gỡ app cũ mới cài được bản mới.
[ -f $K ] || { (umask 077; openssl rand -hex 16 > $D/release.pass); keytool -genkeypair -keystore $K -storepass:file $D/release.pass -alias k -keyalg RSA -keysize 2048 -validity 10000 -dname CN=phone-connector 2>/dev/null; chmod 600 $K; }
$B/aapt2 compile --dir res -o $O/res.zip
$B/aapt2 link -I $J --manifest AndroidManifest.xml -o $O/a.apk $O/res.zip
javac -nowarn -source 17 -target 17 -encoding UTF-8 -cp $J -d $O/c $(find src -name '*.java')
$B/d8 --release --min-api 30 --lib $J --output $O $(find $O/c -name '*.class')
(cd $O && zip -qj a.apk classes.dex)
$B/zipalign -f 4 $O/a.apk $O/b.apk
$B/apksigner sign --ks $K --ks-pass file:$D/release.pass --out $D/phone-connector.apk $O/b.apk
rm -f $D/phone-connector.apk.idsig; ls -l $D/phone-connector.apk
