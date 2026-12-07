#!/command/with-contenv bash
# Abaqera: say plainly at start-up why lecture recording would fail. Prints "ABAQERA-CHECK OK|FAIL|WARN ..." lines to
# the Jibri container log (Coolify, service "jibri"). Never stops the container.

ok()   { echo "ABAQERA-CHECK OK   $*"; }
fail() { echo "ABAQERA-CHECK FAIL $*"; }
warn() { echo "ABAQERA-CHECK WARN $*"; }

# 1. Shared memory for Chrome (the image refuses to start below 2 GB, this just says it plainly). Audio goes through
#    PulseAudio inside the container since docker-jitsi-meet stable-11146: the snd-aloop host module is no longer needed.
shm=$(df -Pm /dev/shm 2>/dev/null | awk 'NR==2 {print $2}')
if [ "${shm:-0}" -ge 2000 ] 2>/dev/null; then
    ok "shm: /dev/shm is ${shm} MB"
else
    fail "shm: /dev/shm is ${shm:-?} MB, Chrome needs 2 GB (shm_size: 2gb on the jibri service)"
fi

# 2. The address Jibri's Chrome opens.
if [ -z "${PUBLIC_URL}" ]; then
    fail "PUBLIC_URL is empty: Jibri would open https://${XMPP_DOMAIN}/<room>, which does not resolve"
elif ! command -v curl >/dev/null 2>&1; then
    ok "web: PUBLIC_URL=${PUBLIC_URL} (curl not in the image, reachability not checked)"
else
    # Same certificate rule as Jibri's Chrome (IGNORE_CERTIFICATE_ERRORS).
    insecure=""
    case "${IGNORE_CERTIFICATE_ERRORS:-}" in 1|true|TRUE|True) insecure="-k" ;; esac
    code=$(curl -s ${insecure} -o /dev/null -m 15 -w '%{http_code}' "${PUBLIC_URL}/" 2>/dev/null)
    rc=$?
    if [ "${code}" -ge 200 ] 2>/dev/null && [ "${code}" -lt 400 ]; then
        ok "web: ${PUBLIC_URL} answers HTTP ${code}"
    elif [ "${rc}" -eq 60 ] || [ "${rc}" -eq 35 ]; then
        fail "web: ${PUBLIC_URL} has an untrusted or broken TLS certificate (curl exit ${rc}): Jibri's Chrome will not open it"
    else
        fail "web: ${PUBLIC_URL} answers HTTP ${code} from inside the container (DNS, proxy or Cloudflare blocking the server itself?)"
    fi
fi

# 3. XMPP accounts used to join and to record.
[ -n "${JIBRI_XMPP_PASSWORD}" ] && ok "xmpp: jibri password set" || fail "xmpp: JIBRI_XMPP_PASSWORD is empty (SERVICE_PASSWORD_JIBRI in Coolify)"
[ -n "${JIBRI_RECORDER_PASSWORD}" ] && ok "xmpp: recorder password set" || fail "xmpp: JIBRI_RECORDER_PASSWORD is empty (SERVICE_PASSWORD_RECORDER in Coolify)"

# 4. Where finished recordings go.
[ -n "${RECORDER_API_URL}" ] && ok "api: RECORDER_API_URL=${RECORDER_API_URL}" || warn "api: RECORDER_API_URL is empty: files are recorded but not registered in the dashboard"
[ -n "${RECORDER_SECRET}" ] && ok "api: RECORDER_SECRET set" || warn "api: RECORDER_SECRET is empty: files are recorded but not registered in the dashboard"
for dir in "${JIBRI_RECORDING_DIR:-/storage/recordings}" "${RECORDINGS_ROOT:-/recordings}"; do
    if [ -d "${dir}" ] && [ -w "${dir}" ]; then
        free=$(df -Pm "${dir}" 2>/dev/null | awk 'NR==2 {print $4}')
        ok "disk: ${dir} is writable, ${free:-?} MB free"
    elif [ -d "${dir}" ]; then
        fail "disk: ${dir} is not writable by uid $(id -u) (Jibri runs unprivileged since stable-11146)"
    else
        warn "disk: ${dir} does not exist"
    fi
done

exit 0
