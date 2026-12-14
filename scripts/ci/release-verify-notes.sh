#!/usr/bin/env bash
# Renders .github/release-notes/verify.md for the current release tag.
# ci.yml appends the result to the GitHub release body only; the Play
# and TestFlight notes come from release-notes.sh alone. To change the
# wording, edit the template, not this script.
#
# Placeholders: {{TAG}} (release-1.5.1), {{VERSION}} (1.5.1),
# {{APK}} (glow-1.5.1.apk).
#
# Usage: GITHUB_REF_NAME=release-1.5.1 scripts/ci/release-verify-notes.sh

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATE="${GLOW_VERIFY_TEMPLATE:-$HERE/../../.github/release-notes/verify.md}"

TAG="${GITHUB_REF_NAME:?GITHUB_REF_NAME must be set, e.g. release-1.5.1}"
if [[ ! "$TAG" =~ ^release-([0-9]+\.[0-9]+\.[0-9]+)$ ]]; then
  echo "not a release tag: $TAG" >&2
  exit 1
fi
VERSION="${BASH_REMATCH[1]}"
APK="glow-${VERSION}.apk"

[[ -r "$TEMPLATE" ]] || { echo "template not found: $TEMPLATE" >&2; exit 1; }

out="$(sed -e "s/{{TAG}}/${TAG}/g" \
           -e "s/{{VERSION}}/${VERSION}/g" \
           -e "s/{{APK}}/${APK}/g" "$TEMPLATE")"
if grep -q '{{' <<<"$out"; then
  echo "unfilled placeholder in $TEMPLATE:" >&2
  grep -n '{{' <<<"$out" >&2
  exit 1
fi
printf '%s\n' "$out"
