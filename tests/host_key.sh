#!/bin/bash
# Checks that the command hook talks only to a gateway whose key we know.
# Runs the real hook and the real ssh; needs network access to ssh.getmac.io.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT
failed=0

# Stand in for the API: the hook only asks it for the VM's ID.
mkdir "${TMP}/bin"
cat > "${TMP}/bin/curl" <<'C'
#!/bin/bash
while [[ $# -gt 0 ]]; do [[ "$1" == "-o" ]] && out="$2"; shift; done
echo '{"instances":[{"id":"00000000-0000-0000-0000-000000000000","name":"buildkite-b-s"}]}' > "${out}"
printf 200
C
chmod +x "${TMP}/bin/curl"
ssh-keygen -q -t ed25519 -N '' -f "${TMP}/key"

run_hook() { # run_hook <plugin directory>
  PATH="${TMP}/bin:${PATH}" GETMAC_CLOUD_API_KEY=x BUILDKITE_BUILD_ID=b BUILDKITE_STEP_ID=s BUILDKITE_COMMAND=true \
    BUILDKITE_PLUGIN_GETMAC_SSH_PRIVATE_KEY_PATH="${TMP}/key" "$1/hooks/command" 2>&1
}
expect() { # expect <what> <output> <text>
  if [[ "$2" == *"$3"* ]]; then echo "ok   $1"; else echo "FAIL $1: $2"; failed=1; fi
}

# Our gateway is recognised, and then refuses the unknown login key.
expect "the real gateway is accepted" "$(run_hook "${ROOT}")" "Permission denied"

# With another key on record, the same gateway must be refused.
cp -R "${ROOT}/hooks" "${ROOT}/lib" "${TMP}/"
echo "ssh.getmac.io $(cut -d' ' -f1,2 "${TMP}/key.pub")" > "${TMP}/lib/known_hosts"
expect "an unknown gateway is refused" "$(run_hook "${TMP}")" "Host key verification failed"

exit "${failed}"
