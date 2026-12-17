# Verifying a Glow release

Each [GitHub release](https://github.com/breez/glow-app/releases) can be
checked three independent ways. Any one of them is worth doing; together
they cover who vouches for the file, who signed the app, and where it was
built. Each release's notes also carry the GPG steps below with that
release's file names filled in, ready to copy and paste.

## 1. GPG signature

From release 1.5.1 onward, each release carries `SHA256SUMS` and its
detached signature `SHA256SUMS.asc`, made with the Glow release key.
Download both next to the APK, then:

```bash
# Import the release key (once).
curl -sL https://raw.githubusercontent.com/breez/glow-app/main/keys/glow-release-signing-key.asc | gpg --import

# Check the signature on the checksums.
gpg --verify SHA256SUMS.asc SHA256SUMS

# Check the APK against the checksums.
sha256sum -c --ignore-missing SHA256SUMS          # Linux
shasum -a 256 -c --ignore-missing SHA256SUMS      # macOS
```

`gpg --verify` must print `Good signature from "BREEZ DEVELOPMENT LTD
(Glow Release Signing Key) <contact@breez.technology>"` and the key
fingerprint below. GnuPG also warns that the key "is not certified with a
trusted signature" unless you have certified it yourself; that warning is
expected. The checksum step must print `OK` next to the APK's name.

Release key fingerprint:

```
1806 AC56 F462 F768 3FE8  148A 302E 6CF2 C4D8 5C24
```

The same key is published on [keys.openpgp.org](https://keys.openpgp.org),
so you can compare the fingerprint against a second source.

## 2. Android signing certificate

The APK on GitHub is the universal APK that Google Play builds from our
bundle, so it carries the same Play App Signing certificate as the Play
Store install. With the Android SDK build tools:

```bash
apksigner verify --print-certs glow-*.apk
```

The `SHA-256 digest` must be:

```
7af976f7e832dd5fadcdad9a407d08a42128f275edf4e3ba3bb3cafe73cd8993
```

## 3. Build provenance

The release workflow publishes a signed provenance attestation for every
APK. With the [GitHub CLI](https://cli.github.com):

```bash
gh attestation verify glow-*.apk --repo breez/glow-app
```

This shows that the file came out of this repository's release workflow
for that tag.
