#!/usr/bin/env bash
# Prints the "Verifying the release" section that ci.yml appends to the
# GitHub release body (not to the Play or TestFlight notes). The steps
# mirror VERIFYING.md and assume the maintainer signs SHA256SUMS with
# scripts/release/sign-release.sh before publishing.
#
# Usage: GITHUB_REF_NAME=release-1.5.1 scripts/ci/release-verify-notes.sh

set -euo pipefail

TAG="${GITHUB_REF_NAME:?GITHUB_REF_NAME must be set, e.g. release-1.5.1}"
if [[ ! "$TAG" =~ ^release-([0-9]+\.[0-9]+\.[0-9]+)$ ]]; then
  echo "not a release tag: $TAG" >&2
  exit 1
fi
VERSION="${BASH_REMATCH[1]}"
APK="glow-${VERSION}.apk"
BASE="https://github.com/breez/glow-app/releases/download/${TAG}"

cat <<EOF

### Verifying the release

\`SHA256SUMS\` lists the hash of every file in this release, and \`SHA256SUMS.asc\` is its signature made with the Glow release key. To check the APK, you need \`gpg\` installed.

Download the APK, the checksums and the signature:

\`\`\`
curl -LO ${BASE}/${APK} \\
     -LO ${BASE}/SHA256SUMS \\
     -LO ${BASE}/SHA256SUMS.asc
\`\`\`

Import the Glow release key and check that its fingerprint is \`1806 AC56 F462 F768 3FE8  148A 302E 6CF2 C4D8 5C24\`:

\`\`\`
curl -sL https://raw.githubusercontent.com/breez/glow-app/main/keys/glow-release-signing-key.asc | gpg --import
gpg --fingerprint contact@breez.technology
\`\`\`

Check the signature, then the APK:

\`\`\`
gpg --verify SHA256SUMS.asc SHA256SUMS
grep ${APK} SHA256SUMS | sha256sum --check        # macOS: shasum -a 256 --check
\`\`\`

\`gpg --verify\` should print \`Good signature from "BREEZ DEVELOPMENT LTD (Glow Release Signing Key) <contact@breez.technology>"\`, and the last step \`${APK}: OK\`. Other ways to verify, including the APK signing certificate and build provenance, are in [VERIFYING.md](https://github.com/breez/glow-app/blob/main/VERIFYING.md).
EOF
