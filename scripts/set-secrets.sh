#!/bin/zsh
# Stores the release secrets in the GitHub repo. You run this script yourself.
# It uses the vucetica account and does not change the active gh account.
# It asks for each value, checks it, and never writes it to a file or to the screen.
set -euo pipefail

repo=vucetica/loose-threads
team=8594MRU6A8
GH_TOKEN=$(gh auth token --user vucetica) || { echo "Sign in first: gh auth login --hostname github.com --web" >&2; exit 1; }
export GH_TOKEN
gh repo view "$repo" >/dev/null || { echo "The repo $repo does not exist yet." >&2; exit 1; }

put() { printf %s "$2" | gh secret set "$1" -R "$repo"; }

ask_file() {  # <question>; the result is in $file
    while true; do
        read "file?$1 (drag the file here, or press Return to skip): "
        file=${${(Q)file}%% }
        [[ -z "$file" || -f "$file" ]] && return
        echo "  This file does not exist."
    done
}

certificate() {  # <prefix> <certificate name>
    ask_file "$2, as a .p12 file"
    [[ -z "$file" ]] && return
    local password subject
    read -s "password?  Password of this file: "; echo
    subject=$(P12_PASSWORD="$password" openssl pkcs12 -in "$file" -passin env:P12_PASSWORD -nokeys -clcerts -legacy 2>/dev/null | openssl x509 -noout -subject 2>/dev/null) ||
    subject=$(P12_PASSWORD="$password" openssl pkcs12 -in "$file" -passin env:P12_PASSWORD -nokeys -clcerts 2>/dev/null | openssl x509 -noout -subject 2>/dev/null) ||
        { echo "  The password is wrong, or this is not a .p12 file. Nothing was stored." >&2; exit 1; }
    [[ "$subject" == *"$2"* && "$subject" == *"$team"* ]] || { echo "  This is a different certificate: $subject" >&2; exit 1; }
    put "$1_BASE64" "$(base64 -i "$file")"
    put "$1_PASSWORD" "$password"
}

gh variable set TEAM_ID -R "$repo" --body "$team"
put KEYCHAIN_PASSWORD "$(openssl rand -hex 24)"

ask_file "App Store Connect API key, AuthKey_XXXX.p8"
if [[ -n "$file" ]]; then
    grep -q "BEGIN PRIVATE KEY" "$file" || { echo "  This is not an API key file." >&2; exit 1; }
    guess=${${file:t:r}#AuthKey_}
    read "key?  Key ID [$guess]: "
    read "issuer?  Issuer ID: "
    [[ "$issuer" =~ '^[0-9a-fA-F-]{36}$' ]] || { echo "  An issuer ID has 36 characters." >&2; exit 1; }
    put ASC_KEY_ID "${key:-$guess}"
    put ASC_ISSUER_ID "$issuer"
    put ASC_KEY_BASE64 "$(base64 -i "$file")"
fi

certificate DEVID_CERT "Developer ID Application"
certificate DIST_CERT "Apple Distribution"
certificate INSTALLER_CERT "3rd Party Mac Developer Installer"

ask_file "Mac App Store profile, .provisionprofile"
if [[ -n "$file" ]]; then
    plist=$(security cms -D -i "$file" 2>/dev/null) || { echo "  This is not a profile." >&2; exit 1; }
    [[ "$plist" == *"$team.us.vucetic.loosethreads<"* && "$plist" == *"<string>OSX</string>"* ]] ||
        { echo "  This profile is not a Mac profile for us.vucetic.loosethreads." >&2; exit 1; }
    put PROVISIONING_PROFILE_BASE64 "$(base64 -i "$file")"
fi

echo; echo "The repo now has these secrets:"; gh secret list -R "$repo"
