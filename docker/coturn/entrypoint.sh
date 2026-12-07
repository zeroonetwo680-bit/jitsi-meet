#!/bin/bash
# Abaqera TURN server: get / renew the TLS certificate, then run coturn with Jitsi's shared-secret auth.
# Lines start with "TURN:" so they are easy to find in the Coolify log of the "turn" service.
set -u

DOMAIN="${TURN_DOMAIN:-}"
SECRET="${TURN_SECRET:-}"
EXTERNAL_IP="${TURN_EXTERNAL_IP:-}"
PORT="${TURN_PORT:-3478}"
TLS_PORT="${TURNS_PORT:-5349}"
MIN_PORT="${TURN_MIN_PORT:-49160}"
MAX_PORT="${TURN_MAX_PORT:-49359}"
STATE=/var/lib/coturn
CERT_DIR="$STATE/certs"
ACME=(/opt/acme/acme.sh --home "$STATE/acme" --config-home "$STATE/acme" --server letsencrypt --log-level 1)

log() { echo "TURN: $*"; }

if [ -z "$DOMAIN" ] || [ -z "$SECRET" ] || [ -z "$EXTERNAL_IP" ]; then
    log "TURN_HOST, the TURN secret (SERVICE_PASSWORD_TURN) or JVB_ADVERTISE_IPS is empty: TURN is off. See docs/jitsi-turn.md"
    exec sleep 2147483647
fi

mkdir -p "$CERT_DIR" "$STATE/acme"

issue_cert() {
    if [ -z "${CF_Token:-}" ]; then
        [ -s "$CERT_DIR/fullchain.pem" ] && { log "CF_Token is empty: using the existing certificate, it will not renew"; return; }
        log "CF_Token is empty: no certificate, TURN over TLS (port $TLS_PORT) stays off; plain TURN on $PORT still works"
        return
    fi
    # Exit code 2 = certificate already valid, nothing to do.
    "${ACME[@]}" --issue --dns dns_cf -d "$DOMAIN" --keylength ec-256
    rc=$?
    if [ "$rc" -ne 0 ] && [ "$rc" -ne 2 ]; then
        log "could not get a certificate for $DOMAIN (acme.sh exit $rc): check CF_Token and the DNS record"
        return
    fi
    "${ACME[@]}" --install-cert -d "$DOMAIN" --ecc \
        --fullchain-file "$CERT_DIR/fullchain.pem" --key-file "$CERT_DIR/privkey.pem" >/dev/null \
        || log "could not install the certificate"
}

issue_cert

ARGS=(
    --listening-port="$PORT"
    --external-ip="$EXTERNAL_IP"
    --realm="$DOMAIN"
    --server-name="$DOMAIN"
    --use-auth-secret
    --static-auth-secret="$SECRET"
    --min-port="$MIN_PORT"
    --max-port="$MAX_PORT"
    --fingerprint
    --no-multicast-peers
    --stale-nonce=600
    --log-file=stdout
    --simple-log
    --pidfile="$STATE/turnserver.pid"
    # Relay only to public addresses: never let TURN reach the VPS's private / Docker networks.
    --denied-peer-ip=0.0.0.0-0.255.255.255
    --denied-peer-ip=10.0.0.0-10.255.255.255
    --denied-peer-ip=100.64.0.0-100.127.255.255
    --denied-peer-ip=127.0.0.0-127.255.255.255
    --denied-peer-ip=169.254.0.0-169.254.255.255
    --denied-peer-ip=172.16.0.0-172.31.255.255
    --denied-peer-ip=192.0.0.0-192.0.0.255
    --denied-peer-ip=192.168.0.0-192.168.255.255
    --denied-peer-ip=198.18.0.0-198.19.255.255
    --denied-peer-ip=240.0.0.0-255.255.255.255
    --denied-peer-ip=::1
    --denied-peer-ip=fc00::-fdff:ffff:ffff:ffff:ffff:ffff:ffff:ffff
    --denied-peer-ip=fe80::-febf:ffff:ffff:ffff:ffff:ffff:ffff:ffff
)
if [ -s "$CERT_DIR/fullchain.pem" ] && [ -s "$CERT_DIR/privkey.pem" ]; then
    # DTLS is off by default since coturn 4.19 (--no-dtls no longer exists); browsers use TLS over TCP only.
    ARGS+=(--tls-listening-port="$TLS_PORT" --cert="$CERT_DIR/fullchain.pem" --pkey="$CERT_DIR/privkey.pem")
    log "TURN on $PORT (udp+tcp) and TURN over TLS on $TLS_PORT for $DOMAIN, relay ports $MIN_PORT-$MAX_PORT"
else
    ARGS+=(--no-tls)
    log "TURN on $PORT (udp+tcp) only, no certificate yet for $DOMAIN"
fi

turnserver "${ARGS[@]}" &
PID=$!
trap 'kill -TERM "$PID" 2>/dev/null; wait "$PID"; exit 0' TERM INT

# Renew once a day; coturn reloads the certificate on SIGUSR2 without dropping calls. Wake up as soon as turnserver
# exits too, so the container stops and Docker restarts it instead of looking healthy with no TURN running.
while kill -0 "$PID" 2>/dev/null; do
    sleep 86400 &
    SLEEP_PID=$!
    wait -n "$PID" "$SLEEP_PID"
    if ! kill -0 "$PID" 2>/dev/null; then
        kill "$SLEEP_PID" 2>/dev/null
        break
    fi
    [ -n "${CF_Token:-}" ] || continue
    before=$(cksum "$CERT_DIR/fullchain.pem" 2>/dev/null)
    if [ -z "$before" ]; then
        issue_cert
    else
        "${ACME[@]}" --cron >/dev/null 2>&1
    fi
    after=$(cksum "$CERT_DIR/fullchain.pem" 2>/dev/null)
    if [ -n "$after" ] && [ "$before" != "$after" ]; then
        if [ -z "$before" ]; then
            log "certificate obtained, restarting to turn on TLS"
            kill -TERM "$PID"; wait "$PID"; exit 1
        fi
        log "certificate renewed, reloading"
        kill -USR2 "$PID"
    fi
done
log "turnserver stopped"
exit 1
