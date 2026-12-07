# TURN relay for students whose network blocks UDP 10000 (offices, hotels, some VPNs): their browser sends media to
# this server over TCP/TLS and coturn relays it to the JVB. See docs/jitsi-turn.md.
# The certificate for TURN over TLS comes from Let's Encrypt via acme.sh with a Cloudflare DNS challenge (ports 80
# and 443 belong to Coolify's proxy, so the HTTP challenge cannot be used).
FROM coturn/coturn:4.19.2-r0-alpine

USER root
ARG ACME_SH_VERSION=3.1.7
RUN apk add --no-cache curl openssl \
 && mkdir -p /opt/acme \
 && curl -fsSL "https://github.com/acmesh-official/acme.sh/archive/refs/tags/${ACME_SH_VERSION}.tar.gz" \
    | tar -xz --strip-components=1 -C /opt/acme \
 && chmod -R a+rX /opt/acme

COPY entrypoint.sh /opt/abaqera/turn-entrypoint.sh
RUN sed -i 's/\r$//' /opt/abaqera/turn-entrypoint.sh && chmod 0755 /opt/abaqera/turn-entrypoint.sh

USER nobody:nogroup
ENTRYPOINT ["/opt/abaqera/turn-entrypoint.sh"]
CMD []
