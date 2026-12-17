#!/usr/bin/env bash
# build-ios-ipa.sh — produce a signed IPA.
#
# Expects import-ios-cert.sh to have been run first (keychain +
# provisioning profile installed). Writes:
#   build/App.xcarchive/ — archive output
#   build/App.ipa        — exported IPA
#
# Arguments:
#   $1  configuration — Debug | Release (default: Debug)
#   $2  export method — release-testing | app-store-connect (default: release-testing)
#
# Export method maps to downstream distribution:
#   release-testing     → Firebase App Distribution (ios-preview job)
#   app-store-connect   → TestFlight (ios-release job)
# The installed provisioning profile MUST match the chosen method
# (Ad Hoc profile for release-testing export, App-Store-distribution
# profile for app-store-connect export) or xcodebuild fails to find a
# usable profile.
#
# Apple renamed the underlying profile type / export method names in
# Xcode 15.3–26.x. Both old names are accepted as deprecated aliases
# and silently remapped:
#   ad-hoc     → release-testing
#   app-store  → app-store-connect
# The generated exportOptions.plist always writes the modern name so
# Xcode 26 doesn't emit deprecation warnings.

set -euo pipefail

CONFIGURATION="${1:-Debug}"
METHOD="${2:-release-testing}"

case "$METHOD" in
  release-testing|app-store-connect) ;;
  ad-hoc)
    echo "warning: method 'ad-hoc' is deprecated; auto-mapping to 'release-testing' (Xcode 15.3+)" >&2
    METHOD="release-testing"
    ;;
  app-store)
    echo "warning: method 'app-store' is deprecated; auto-mapping to 'app-store-connect' (Xcode 26+)" >&2
    METHOD="app-store-connect"
    ;;
  *) echo "error: unsupported method '$METHOD' (expected release-testing | app-store-connect)" >&2; exit 2 ;;
esac

BUILD_DIR="build"
ARCHIVE_PATH="$BUILD_DIR/App.xcarchive"
EXPORT_OPTIONS_PATH="$BUILD_DIR/exportOptions.plist"

mkdir -p "$BUILD_DIR"

# Explicit exportOptions.plist with a provisioningProfiles map so
# xcodebuild uses EXACTLY the profile we installed, rather than
# falling back to the strict entitlement-intersection check that
# rejects wildcard `*` profiles against apps declaring specific
# domains (seen in Xcode 26 with Associated Domains capability).
#
# Use xcodebuild -showBuildSettings to resolve the configuration's
# actual PRODUCT_BUNDLE_IDENTIFIER rather than parsing pbxproj by
# object UUID (fragile — UUIDs are Xcode-generated).
BUNDLE_ID="$(
  xcodebuild -project ios/App/App.xcodeproj -scheme App -configuration "$CONFIGURATION" -showBuildSettings 2>/dev/null \
    | awk '$1 == "PRODUCT_BUNDLE_IDENTIFIER" {print $3; exit}'
)"
if [[ -z "$BUNDLE_ID" ]]; then
  echo "error: could not resolve PRODUCT_BUNDLE_IDENTIFIER for $CONFIGURATION via xcodebuild -showBuildSettings" >&2
  exit 1
fi
echo "Bundle ID for $CONFIGURATION: $BUNDLE_ID"
echo "Profile specifier: ${PROVISIONING_PROFILE_SPECIFIER:-<unset>}"

cat > "$EXPORT_OPTIONS_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key>
  <string>${METHOD}</string>
  <key>teamID</key>
  <string>${DEVELOPMENT_TEAM:?DEVELOPMENT_TEAM must be set}</string>
  <key>compileBitcode</key>
  <false/>
  <key>signingStyle</key>
  <string>manual</string>
  <key>signingCertificate</key>
  <string>Apple Distribution</string>
  <key>provisioningProfiles</key>
  <dict>
    <key>${BUNDLE_ID}</key>
    <string>${PROVISIONING_PROFILE_SPECIFIER:?PROVISIONING_PROFILE_SPECIFIER must be set (run import-ios-cert.sh first)}</string>
  </dict>
  <key>stripSwiftSymbols</key>
  <true/>
  <key>thinning</key>
  <string>&lt;none&gt;</string>
</dict>
</plist>
EOF
echo "==> exportOptions.plist:"
cat "$EXPORT_OPTIONS_PATH"

echo "==> xcodebuild archive ($CONFIGURATION, method=$METHOD)"

# Manual signing via the pre-installed profile. import-ios-cert.sh
# (upstream CI step) extracts the profile Name + Team ID from the
# .mobileprovision and exports them to GITHUB_ENV; we read them here
# and pass them as xcodebuild build-setting overrides.
#
# The committed pbxproj has `CODE_SIGN_STYLE = Automatic` (Xcode
# default for new Capacitor projects) + no DEVELOPMENT_TEAM, so
# xcodebuild fails without these overrides:
#
#   "Signing for App requires a development team. Select a
#    development team in the Signing & Capabilities editor."
#
# We DON'T touch the pbxproj — this pattern lets devs keep the
# project open in Xcode with automatic signing for local dev while
# CI forces deterministic manual signing.
#
# -allowProvisioningUpdates is intentionally NOT passed: we want CI
# to fail loudly if the installed profile doesn't match, rather than
# silently downloading a new one from Apple (which would require
# ASC credentials we're not always providing).
XCODE_BUILD_SETTINGS=(
  "CODE_SIGN_STYLE=Manual"
  "DEVELOPMENT_TEAM=${DEVELOPMENT_TEAM:?DEVELOPMENT_TEAM must be set (run import-ios-cert.sh first)}"
  # Not PROVISIONING_PROFILE_SPECIFIER itself: a command-line setting
  # applies to every target, and Capacitor 9 builds from source as a
  # Swift package whose resource bundle target (Capacitor_Capacitor)
  # fails the archive when handed a profile. The App target alone
  # reads this variable into PROVISIONING_PROFILE_SPECIFIER
  # (project.pbxproj); it is empty for local automatic signing.
  "GLOW_PROVISIONING_PROFILE_SPECIFIER=${PROVISIONING_PROFILE_SPECIFIER:?PROVISIONING_PROFILE_SPECIFIER must be set (run import-ios-cert.sh first)}"
  # "Apple Distribution" matches both ad-hoc and app-store certs;
  # our single cert is of this exact identity.
  "CODE_SIGN_IDENTITY=Apple Distribution"
)

# Pipe through xcpretty when available for human-readable output, but
# don't mask xcodebuild's exit code when it's missing. The previous
# `| xcpretty || true` swallowed both xcpretty-missing AND archive
# failures, hiding real errors.
if command -v xcpretty >/dev/null 2>&1; then
  set -o pipefail
  xcodebuild archive \
    -project ios/App/App.xcodeproj \
    -scheme App \
    -configuration "$CONFIGURATION" \
    -destination "generic/platform=iOS" \
    -archivePath "$ARCHIVE_PATH" \
    "${XCODE_BUILD_SETTINGS[@]}" \
    | xcpretty
else
  xcodebuild archive \
    -project ios/App/App.xcodeproj \
    -scheme App \
    -configuration "$CONFIGURATION" \
    -destination "generic/platform=iOS" \
    -archivePath "$ARCHIVE_PATH" \
    "${XCODE_BUILD_SETTINGS[@]}"
fi

echo "==> xcodebuild -exportArchive"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportOptionsPlist "$EXPORT_OPTIONS_PATH" \
  -exportPath "$BUILD_DIR"

# exportArchive names the IPA after the scheme by default.
if [[ -f "$BUILD_DIR/App.ipa" ]]; then
  echo "==> IPA: $BUILD_DIR/App.ipa"
else
  echo "error: IPA not produced at $BUILD_DIR/App.ipa" >&2
  ls -la "$BUILD_DIR" >&2
  exit 1
fi
