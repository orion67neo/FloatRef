set -euo pipefail
app=Payload/FloatRef.app
sed -n "/^enum Control:/,/^}/p" App.swift > "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/controls.swift"
cat test.swift >> "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/controls.swift"
xcrun swift "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/controls.swift"
mkdir -p "$app"
xcrun --sdk iphoneos swiftc -parse-as-library -swift-version 5 -O -target arm64-apple-ios17.0 -sdk "$(xcrun --sdk iphoneos --show-sdk-path)" App.swift -o "$app/FloatRef"
cp Info.plist "$app/"
xcrun vtool -show-build "$app/FloatRef" | grep "platform IOS"
lipo "$app/FloatRef" -verify_arch arm64
plutil -lint "$app/Info.plist"
ditto -c -k --keepParent Payload FloatRef.ipa
unzip -t FloatRef.ipa
