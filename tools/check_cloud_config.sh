#!/usr/bin/env bash
# Checks the Firebase build values before they are compiled in. All of them
# empty is fine: cloud backup stays unavailable. Only names are printed; the
# values are public identifiers but are kept out of the log anyway.
set -euo pipefail
api_key="${FIREBASE_API_KEY:-}"
server="${GOOGLE_SERVER_CLIENT_ID:-}"
ios="${GOOGLE_IOS_CLIENT_ID:-}"
client='^[0-9]+-[a-z0-9]+\.apps\.googleusercontent\.com$'
fail=0
error() { echo "::error::$1"; fail=1; }

if [[ -z "$api_key$server$ios" ]]; then
    echo "Cloud backup: not configured (FIREBASE_API_KEY, GOOGLE_SERVER_CLIENT_ID and GOOGLE_IOS_CLIENT_ID are empty)."
    exit 0
fi
[[ -n "$api_key" ]] || error "FIREBASE_API_KEY is empty but other cloud values are set."
[[ -n "$server" ]] || error "GOOGLE_SERVER_CLIENT_ID is empty but other cloud values are set."
if [[ -n "$api_key" && ! "$api_key" =~ ^AIza[0-9A-Za-z_-]{35}$ ]]; then
    error "FIREBASE_API_KEY does not look like a Firebase Web API key (AIza…, 39 characters)."
fi
if [[ -n "$server" && ! "$server" =~ $client ]]; then
    error "GOOGLE_SERVER_CLIENT_ID must be the Web client ID: 123-abc.apps.googleusercontent.com"
fi
if [[ -n "$ios" && ! "$ios" =~ $client ]]; then
    error "GOOGLE_IOS_CLIENT_ID must be the iOS client ID: 123-abc.apps.googleusercontent.com"
fi
if [[ -n "$ios" && "$ios" == "$server" ]]; then
    error "GOOGLE_IOS_CLIENT_ID must be the iOS client, not the Web client."
fi
(( fail == 0 )) || exit 1
echo "Cloud backup: Android configured; iOS $([[ -n "$ios" ]] && echo configured || echo 'hidden (no GOOGLE_IOS_CLIENT_ID)')."
