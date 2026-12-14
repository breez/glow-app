
<details>
<summary><b>Verifying the release</b></summary>

To verify the release, you'll need `gpg` or `gpg2` installed. Breez puts the hashes of the release files in a `SHA256SUMS` file, which is then signed with the Glow release GPG key. To check the signature, follow these steps.

Download `{{APK}}`, `SHA256SUMS` and `SHA256SUMS.asc` from the release assets:

```
curl \
-LO https://github.com/breez/glow-app/releases/download/{{TAG}}/{{APK}} \
-LO https://github.com/breez/glow-app/releases/download/{{TAG}}/SHA256SUMS \
-LO https://github.com/breez/glow-app/releases/download/{{TAG}}/SHA256SUMS.asc
```

Download the Glow release GPG key:

```
curl -sL https://raw.githubusercontent.com/breez/glow-app/main/keys/glow-release-signing-key.asc | gpg --dearmor > glow-release-signing-key.gpg
```

Check that the fingerprint is `1806 AC56 F462 F768 3FE8  148A 302E 6CF2 C4D8 5C24`:

```
gpg --show-keys --fingerprint < glow-release-signing-key.gpg
```

Check the signature of the `SHA256SUMS` file:

```
gpgv --keyring ./glow-release-signing-key.gpg SHA256SUMS.asc SHA256SUMS
```

The output should end with:

```
gpgv:                using EDDSA key 1806AC56F462F7683FE8148A302E6CF2C4D85C24
gpgv: Good signature from "BREEZ DEVELOPMENT LTD (Glow Release Signing Key) <contact@breez.technology>"
```

Finally, check the APK's hash (on macOS, use `shasum -a 256 -c --ignore-missing SHA256SUMS`):

```
sha256sum -c --ignore-missing SHA256SUMS
```

This should print:

```
{{APK}}: OK
```

Other ways to verify, including the APK signing certificate and build provenance, are in [VERIFYING.md](https://github.com/breez/glow-app/blob/main/VERIFYING.md).

</details>
