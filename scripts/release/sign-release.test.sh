#!/usr/bin/env bash
# Self-check for sign-release.sh. Needs gpg and sha256sum or shasum.
#
#   scripts/release/sign-release.test.sh
#
# Runs the real script against a throwaway keyring and a stub `gh` whose
# "release" is a local directory, so nothing touches GitHub.
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SIGN="$HERE/sign-release.sh"
WORK=$(mktemp -d /tmp/glow-sign-test.XXXXXX)
trap 'gpgconf --homedir "$WORK/gnupg" --kill all >/dev/null 2>&1 || true; rm -rf "$WORK"' EXIT

pass=0 fail=0
ok()  { pass=$((pass + 1)); echo "  ok   : $1"; }
bad() { fail=$((fail + 1)); echo "  FAIL : $1"; }

export GNUPGHOME="$WORK/gnupg"
mkdir -m 700 "$GNUPGHOME"
gen_key() { # <uid> <out.asc>
  gpg --batch --passphrase '' --quick-gen-key "$1" ed25519 sign never >/dev/null 2>&1
  gpg --armor --export "$1" > "$2"
}

echo "building fixtures..."
gen_key "Glow Test Release <release@test.invalid>" "$WORK/release.asc"
# A public key whose secret half we don't hold.
OTHER_HOME="$WORK/other-gnupg"; mkdir -m 700 "$OTHER_HOME"
GNUPGHOME="$OTHER_HOME" gen_key "Someone Else <else@test.invalid>" "$WORK/other.asc"
gpgconf --homedir "$OTHER_HOME" --kill all >/dev/null 2>&1 || true

mkdir -p "$WORK/bin"
cat > "$WORK/bin/gh" <<'STUB'
#!/usr/bin/env bash
# gh stand-in. The release's assets live in $FAKE_RELEASE.
set -euo pipefail
case "$1 $2" in
  "release download")
    dir=; prev=
    for a in "$@"; do [[ $prev == --dir ]] && dir=$a; prev=$a; done
    for f in "$FAKE_RELEASE"/*; do
      case $f in *.apk|*.aab|*.ipa|*/SHA256SUMS) cp "$f" "$dir/" ;; esac
    done ;;
  "attestation verify") [[ ${FAKE_ATTEST_OK:-1} == 1 ]] ;;
  "release upload")
    for a in "${@:4}"; do [[ $a == --* || $a == "$GLOW_REPO" ]] || cp "$a" "$FAKE_RELEASE/"; done ;;
  "release view") ls "$FAKE_RELEASE" ;;
  *) echo "stub gh: unexpected $*" >&2; exit 2 ;;
esac
STUB
chmod +x "$WORK/bin/gh"
export PATH="$WORK/bin:$PATH" GLOW_REPO=test/glow GLOW_SIGN_YES=1

new_release() { # fresh release dir with three binaries
  export FAKE_RELEASE="$WORK/release-$RANDOM$RANDOM"
  mkdir -p "$FAKE_RELEASE"
  echo apk > "$FAKE_RELEASE/glow-9.9.9.apk"
  echo aab > "$FAKE_RELEASE/app-release.aab"
  echo ipa > "$FAKE_RELEASE/App.ipa"
}
run() { "$SIGN" "$@" >"$WORK/out" 2>&1; }
uploaded() { [[ -f $FAKE_RELEASE/SHA256SUMS.asc ]]; }
verifies() {
  local h="$WORK/verify-$RANDOM"; mkdir -m 700 "$h"
  gpg --homedir "$h" --batch --quiet --import "$WORK/release.asc" 2>/dev/null
  gpg --homedir "$h" --batch --verify "$FAKE_RELEASE/SHA256SUMS.asc" "$FAKE_RELEASE/SHA256SUMS" 2>/dev/null \
    && (cd "$FAKE_RELEASE" && sha256sum -c --quiet SHA256SUMS >/dev/null 2>&1)
  local rc=$?; gpgconf --homedir "$h" --kill all >/dev/null 2>&1 || true; return $rc
}

export GLOW_SIGNING_KEY="$WORK/release.asc"

new_release
if run release-9.9.9 && uploaded && verifies; then ok "no SHA256SUMS on release: writes, signs and uploads both"
else bad "no SHA256SUMS on release"; cat "$WORK/out"; fi

new_release
(cd "$FAKE_RELEASE" && sha256sum *.apk *.aab *.ipa > SHA256SUMS)
before=$(cat "$FAKE_RELEASE/SHA256SUMS")
if run release-9.9.9 && uploaded && verifies && [[ $(cat "$FAKE_RELEASE/SHA256SUMS") == "$before" ]]
then ok "CI SHA256SUMS matches: signs it unchanged"
else bad "CI SHA256SUMS matches"; cat "$WORK/out"; fi

new_release
(cd "$FAKE_RELEASE" && sha256sum *.apk *.aab *.ipa > SHA256SUMS)
echo tampered > "$FAKE_RELEASE/glow-9.9.9.apk"
if ! run release-9.9.9 && ! uploaded; then ok "binary differs from CI SHA256SUMS: refuses"
else bad "binary differs from CI SHA256SUMS"; fi

new_release
FAKE_ATTEST_OK=0 run release-9.9.9 && r=0 || r=1
if ((r)) && ! uploaded; then ok "APK without provenance attestation: refuses"
else bad "APK without provenance attestation"; fi

new_release
if ! GLOW_SIGNING_KEY="$WORK/other.asc" run release-9.9.9 && ! uploaded; then ok "secret key not in keyring: refuses"
else bad "secret key not in keyring"; fi

new_release
if ! GLOW_SIGNING_KEY="$WORK/missing.asc" run release-9.9.9; then ok "missing public key file: refuses"
else bad "missing public key file"; fi

if ! run v9.9.9 && ! run; then ok "malformed or missing tag: refuses"
else bad "malformed or missing tag"; fi

echo "$pass passed, $fail failed"
((fail == 0))
