#!/usr/bin/env bash
# Encrypts the existing app signing key for Play App Signing with Google's PEPK tool.
# Inputs (environment):
#   ANDROID_SIGNING_BUNDLE  JSON with keystore (Base64 PKCS#12), password and alias
#   PLAY_ENCRYPTION_KEY     Play Console encryption public key: PEM text (line breaks optional)
#                           or the older hex key
#   PEPK_JAR                Path to pepk.jar
# Output: the encrypted ZIP Play Console asks for. Only Google can decrypt it.
set -euo pipefail

destination="${1:?Pass the output ZIP path}"
pepk="${PEPK_JAR:?Pass the PEPK tool path}"
encryption_key="${PLAY_ENCRYPTION_KEY:-}"
# Public certificate of the v1.9.0 release key.
expected='45f668aa6092eb1ac821ac5f1000fe21f01f5c680f7d7c1da5384704e5f0f6bf'
if [[ -z "${ANDROID_SIGNING_BUNDLE:-}" || -z "$encryption_key" ]]; then
    echo "Configure ANDROID_SIGNING_BUNDLE and pass the Play encryption public key." >&2
    exit 1
fi

umask 077
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

python3 - "$work" <<'PY'
import base64
import json
import os
from pathlib import Path
import sys

try:
    config = json.loads(os.environ['ANDROID_SIGNING_BUNDLE'])
    directory = Path(sys.argv[1])
    directory.joinpath('release.p12').write_bytes(base64.b64decode(config['keystore'], validate=True))
    directory.joinpath('alias').write_text(config['alias'])
    directory.joinpath('password').write_text(config['password'])
except (KeyError, TypeError, ValueError):
    sys.exit('Invalid signing bundle.')
PY
unset ANDROID_SIGNING_BUNDLE
if [[ -n "${GITHUB_ACTIONS:-}" ]]; then
    echo "::add-mask::$(cat "$work/password")"
fi
alias="$(cat "$work/alias")"

export LC_ALL=C
actual="$(keytool -J-Duser.language=en -J-Duser.country=US -list -v \
    -keystore "$work/release.p12" -storetype PKCS12 -storepass:file "$work/password" -alias "$alias" |
    awk '/^[[:space:]]*SHA256:/ { gsub(/:/, "", $2); print tolower($2) }' | sort -u)"
if [[ "$actual" != "$expected" ]]; then
    echo "The signing bundle is not the v1.9.0 app signing key." >&2
    exit 1
fi

# PEPK opens Java keystores. Copy the key into one with the same password.
keytool -importkeystore -noprompt \
    -srckeystore "$work/release.p12" -srcstoretype PKCS12 -srcstorepass:file "$work/password" -srcalias "$alias" \
    -destkeystore "$work/release.jks" -deststoretype JKS -deststorepass:file "$work/password" \
    -destkeypass:file "$work/password" -destalias "$alias" > /dev/null 2>&1

# Accept the key with or without line breaks, as a pasted form field may drop them.
key_body="$(tr -d '\r' <<< "$encryption_key" |
    sed -E 's/-----(BEGIN|END) [A-Z ]+-----//g' | tr -d '[:space:]')"
if [[ "$key_body" =~ ^[0-9a-fA-F]+$ ]]; then
    encryption_args=("--encryptionkey=$key_body")
elif [[ "$key_body" =~ ^[A-Za-z0-9+/]+=*$ ]] && base64 -d <<< "$key_body" > /dev/null 2>&1; then
    {
        echo '-----BEGIN PUBLIC KEY-----'
        fold -w 64 <<< "$key_body"
        echo '-----END PUBLIC KEY-----'
    } > "$work/encryption_public_key.pem"
    openssl pkey -pubin -in "$work/encryption_public_key.pem" -noout
    encryption_args=(--rsa-aes-encryption "--encryption-key-path=$work/encryption_public_key.pem")
else
    echo "The Play encryption key is neither a PEM public key nor a hex key." >&2
    exit 1
fi

# PEPK reads passwords from the terminal only, so answer its prompts through a pseudo-terminal.
python3 "$script_dir/run_with_password_prompts.py" "$work/password" \
    java -jar "$pepk" "--keystore=$work/release.jks" "--alias=$alias" \
    "--output=$work/encrypted.zip" --include-cert "${encryption_args[@]}"

if [[ ! -s "$work/encrypted.zip" ]]; then
    echo "PEPK did not produce the encrypted key." >&2
    exit 1
fi
mv "$work/encrypted.zip" "$destination"
sha256sum "$destination"
