#!/usr/bin/env bash
set -euo pipefail
signer="${1:?Pass apksigner}"
apk="${2:?Pass the APK to verify}"
# Public signing certificate fingerprint from the verified v1.5.0 and v1.6.0 APKs.
expected='45f668aa6092eb1ac821ac5f1000fe21f01f5c680f7d7c1da5384704e5f0f6bf'
verification="$("$signer" verify --print-certs "$apk")"
actual="$(sed -nE 's/^Signer #[0-9]+ certificate SHA-256 digest: ([a-fA-F0-9]+)$/\L\1/p' <<< "$verification")"
if [[ "$actual" != "$expected" ]]; then
  echo "APK does not match the production signing certificate." >&2
  exit 1
fi
