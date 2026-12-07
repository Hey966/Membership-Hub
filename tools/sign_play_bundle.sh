#!/usr/bin/env bash
set -euo pipefail

bundle="${1:?Pass the unsigned Android App Bundle}"
destination="${2:?Pass the signed Android App Bundle path}"
expected="${PLAY_UPLOAD_CERT_SHA256:-}"
expected="${expected,,}"
expected="${expected//:/}"
if [[ ! "$expected" =~ ^[0-9a-f]{64}$ || -z "${PLAY_UPLOAD_SIGNING_BUNDLE:-}" ]]; then
    echo "Configure the Play upload signing bundle and certificate fingerprint." >&2
    exit 1
fi

umask 077
signing_dir="$(mktemp -d)"
trap 'rm -rf "$signing_dir"' EXIT
python3 - "$signing_dir" <<'PY'
import base64
import json
import os
from pathlib import Path
import sys

try:
    config = json.loads(os.environ['PLAY_UPLOAD_SIGNING_BUNDLE'])
    directory = Path(sys.argv[1])
    directory.joinpath('upload.p12').write_bytes(base64.b64decode(config['keystore'], validate=True))
    directory.joinpath('alias').write_text(config['alias'])
    directory.joinpath('password').write_text(config['password'])
except (KeyError, TypeError, ValueError):
    sys.exit('Invalid Play upload signing bundle.')
PY
unset PLAY_UPLOAD_SIGNING_BUNDLE
export LC_ALL=C
alias="$(cat "$signing_dir/alias")"
jarsigner -keystore "$signing_dir/upload.p12" -storetype PKCS12 \
    -storepass:file "$signing_dir/password" -keypass:file "$signing_dir/password" \
    -signedjar "$signing_dir/signed.aab" "$bundle" "$alias"
jarsigner -verify "$signing_dir/signed.aab"
actual="$(keytool -J-Duser.language=en -J-Duser.country=US -printcert -jarfile "$signing_dir/signed.aab" |
    awk '/^[[:space:]]*SHA256:/ { gsub(/:/, "", $2); print tolower($2) }' | sort -u)"
if [[ "$actual" != "$expected" ]]; then
    echo "The bundle signer does not match the Play upload certificate." >&2
    exit 1
fi
mv "$signing_dir/signed.aab" "$destination"
