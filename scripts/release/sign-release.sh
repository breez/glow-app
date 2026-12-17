#!/usr/bin/env bash
# Sign a GitHub Release's SHA256SUMS with the Glow release GPG key.
#
# Run by a maintainer on their own machine, after release-github has
# drafted the release and before it is published. The private key never
# reaches CI. CI writes SHA256SUMS; this script downloads the release's
# own binaries, recomputes every hash, checks each APK's provenance
# attestation, refuses to go on if anything disagrees, and only then signs
# and uploads SHA256SUMS.asc. A release drafted before CI wrote
# SHA256SUMS gets one written here instead.
#
# Usage:
#   scripts/release/sign-release.sh release-M.m.p
#
# Environment:
#   GLOW_REPO         owner/name, default breez/glow-app
#   GLOW_SIGNING_KEY  public key to sign with and verify against,
#                     default keys/glow-release-signing-key.asc
#   GLOW_SIGN_YES=1   skip the confirmation before upload
#
# Needs gh (signed in, with write access to the repo), gpg 2.2.8+, and
# sha256sum or shasum. The secret key must be in your default keyring.
# Keep this file ASCII: macOS's bash 3.2 reads a byte above 0x7F right
# after $NAME as part of the variable name.
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }

TAG=${1:-}
[[ $TAG =~ ^release-[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "usage: sign-release.sh release-M.m.p"

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
REPO=${GLOW_REPO:-breez/glow-app}
KEYFILE=${GLOW_SIGNING_KEY:-$ROOT/keys/glow-release-signing-key.asc}
# Absolute, because the script later works from a temporary directory.
[[ $KEYFILE == /* ]] || KEYFILE="$PWD/$KEYFILE"

for c in gh gpg; do command -v "$c" >/dev/null || die "$c not on PATH"; done
if command -v sha256sum >/dev/null; then sha256() { sha256sum "$@"; }
elif command -v shasum >/dev/null; then sha256() { shasum -a 256 "$@"; }
else die "need sha256sum or shasum"; fi

# The committed public key decides which key signs, so a stray default
# key in the maintainer's keyring can't sign a release by accident.
[[ -f $KEYFILE ]] || die "public key not found: $KEYFILE (see DEVELOPMENT.md, Release signing key)"
FPR=$(gpg --show-keys --with-colons "$KEYFILE" 2>/dev/null | awk -F: '$1=="fpr"{print $10; exit}')
[[ -n $FPR ]] || die "no OpenPGP key in $KEYFILE"
gpg --list-secret-keys "$FPR" >/dev/null 2>&1 || die "secret key $FPR is not in your keyring"

# Short path: gpg's agent socket has a length limit that macOS's TMPDIR
# can exceed.
WORK=$(mktemp -d /tmp/glow-sign.XXXXXX)
trap 'rm -rf "$WORK"' EXIT

echo "downloading ${TAG} from ${REPO}..."
gh release download "$TAG" --repo "$REPO" --dir "$WORK" \
  --pattern '*.apk' --pattern '*.aab' --pattern '*.ipa' --pattern SHA256SUMS
cd "$WORK"

shopt -s nullglob
bins=(*.apk *.aab *.ipa)
((${#bins[@]})) || die "$TAG has no .apk, .aab or .ipa assets"

sha256 "${bins[@]}" | LC_ALL=C sort -k2 > SHA256SUMS.local
UPLOAD=(SHA256SUMS.asc)
if [[ -f SHA256SUMS ]]; then
  LC_ALL=C sort -k2 SHA256SUMS | diff -u - SHA256SUMS.local >&2 \
    || die "SHA256SUMS on $TAG does not match the release's own files"
  echo "SHA256SUMS on the release matches the downloaded files"
else
  echo "$TAG has no SHA256SUMS; writing one"
  cp SHA256SUMS.local SHA256SUMS
  UPLOAD=(SHA256SUMS SHA256SUMS.asc)
fi

# The release key vouches that these are the files CI built and Play
# signed, so check the APK came from this repo's release workflow before
# putting a signature on it.
for apk in *.apk; do
  gh attestation verify "$apk" --repo "$REPO" >/dev/null \
    || die "$apk has no valid provenance attestation from $REPO"
  echo "$apk: provenance attestation verified"
done

gpg --local-user "$FPR" --armor --detach-sign --output SHA256SUMS.asc SHA256SUMS

# Verify against the committed key alone, in a clean keyring, the same
# way a user will.
mkdir -m 700 gnupg
gpg --homedir gnupg --batch --quiet --import "$KEYFILE"
gpg --homedir gnupg --batch --status-fd 1 --verify SHA256SUMS.asc SHA256SUMS 2>/dev/null \
  | grep -q "^\[GNUPG:\] VALIDSIG .* $FPR\$" \
  || die "signature does not verify against $KEYFILE"

echo
cat SHA256SUMS
echo "signed by $FPR"
if [[ ${GLOW_SIGN_YES:-} != 1 ]]; then
  read -r -p "Upload ${UPLOAD[*]} to $TAG on $REPO? [y/N] " answer
  [[ $answer == [yY] ]] || die "nothing uploaded"
fi

gh release upload "$TAG" --repo "$REPO" --clobber "${UPLOAD[@]}"

assets=$(gh release view "$TAG" --repo "$REPO" --json assets --jq '.assets[].name')
for f in SHA256SUMS SHA256SUMS.asc; do
  grep -qx "$f" <<<"$assets" || die "$f is not on $TAG after upload"
done
echo "done: $TAG carries SHA256SUMS and SHA256SUMS.asc"
