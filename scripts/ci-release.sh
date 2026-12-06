#!/bin/zsh
# The signing key exists only on a disposable GitHub-hosted runner.
set -euo pipefail
set +x
[[ ${GITHUB_ACTIONS:-} == true && ${RUNNER_ENVIRONMENT:-} == github-hosted ]] || {
  print -u2 'Use package-release.py locally; this script requires a GitHub-hosted runner.'; exit 1
}
: "${RUNNER_TEMP:?Missing RUNNER_TEMP}"
for secret in CABINET_SIGNING_P12_BASE64 CABINET_SIGNING_P12_PASSWORD CABINET_SIGNING_IDENTITY CABINET_SPARKLE_PRIVATE_KEY; do
  [[ -n ${(P)secret:-} ]] || { print -u2 "Missing repository secret: $secret"; exit 1; }
done
umask 077
cabinet_work=$(mktemp -d "$RUNNER_TEMP/cabinet-signing.XXXXXX")
export SPARKLE_PRIVATE_KEY_FILE="$cabinet_work/sparkle-ed25519.key"
printf '%s' "$CABINET_SPARKLE_PRIVATE_KEY" > "$SPARKLE_PRIVATE_KEY_FILE"
unset CABINET_SPARKLE_PRIVATE_KEY
cabinet_keychain="$cabinet_work/signing.keychain-db"
cabinet_created=0
cabinet_trusted=0
cabinet_original=("${(@f)$(security list-keychains -d user | python3 -c 'import shlex,sys; print("\n".join(shlex.split(sys.stdin.read())))')}")
bounded() {
  python3 - "$@" <<'PY'
import subprocess,sys
sys.exit(subprocess.run(sys.argv[1:], timeout=25).returncode)
PY
}
cleanup() {
  local result=$?
  trap - EXIT HUP INT TERM
  if (( cabinet_trusted )); then
    bounded sudo -n security remove-trusted-cert -d "$cabinet_work/certificate.pem" || print '::warning::Temporary trust cleanup timed out; this hosted VM will be discarded.'
  fi
  bounded security list-keychains -d user -s "${cabinet_original[@]}" || result=1
  if (( cabinet_created )); then bounded security delete-keychain "$cabinet_keychain" || result=1; fi
  rm -rf -- "$cabinet_work" || result=1
  exit "$result"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
printf '%s' "$CABINET_SIGNING_P12_BASE64" | base64 --decode > "$cabinet_work/identity.p12"
if ! openssl pkcs12 -in "$cabinet_work/identity.p12" -passin env:CABINET_SIGNING_P12_PASSWORD -clcerts -nokeys -out "$cabinet_work/certificate.pem"; then
  openssl pkcs12 -legacy -in "$cabinet_work/identity.p12" -passin env:CABINET_SIGNING_P12_PASSWORD -clcerts -nokeys -out "$cabinet_work/certificate.pem"
fi
cabinet_fingerprint=$(openssl x509 -in "$cabinet_work/certificate.pem" -noout -fingerprint -sha1)
cabinet_fingerprint="${${cabinet_fingerprint#*=}//:/}"
[[ "$cabinet_fingerprint" == "$CABINET_SIGNING_IDENTITY" ]] || { print -u2 'Signing certificate does not match the pinned identity.'; exit 1; }
cabinet_password=$(openssl rand -hex 32)
print "::add-mask::$cabinet_password"
security create-keychain -p "$cabinet_password" "$cabinet_keychain"
cabinet_created=1
security set-keychain-settings -lut 21600 "$cabinet_keychain"
security unlock-keychain -p "$cabinet_password" "$cabinet_keychain"
security list-keychains -d user -s "$cabinet_keychain" "${cabinet_original[@]}"
security import "$cabinet_work/identity.p12" -P "$CABINET_SIGNING_P12_PASSWORD" -t cert -f pkcs12 -k "$cabinet_keychain" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$cabinet_password" "$cabinet_keychain" >/dev/null
cabinet_trusted=1
sudo -n security add-trusted-cert -d -r trustRoot -p codeSign -k "$cabinet_keychain" "$cabinet_work/certificate.pem"
unset CABINET_SIGNING_P12_BASE64 CABINET_SIGNING_P12_PASSWORD cabinet_password
cd "${0:A:h:h}"
python3 scripts/package-release.py
