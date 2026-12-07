# Jibri with the academy's finalize script: when a recording ends it asks the Abaqera API where the lecture belongs
# and moves the files into the organised recordings volume. Keep the tag equal to JITSI_TAG and to the main Dockerfile
# (not an ARG on purpose: Coolify's Dockerfile mode breaks ARG-before-FROM, see the main Dockerfile).
FROM ghcr.io/jitsi/jibri:stable-11509-2

USER root

COPY finalize.sh /opt/abaqera/finalize.sh
RUN sed -i 's/\r$//' /opt/abaqera/finalize.sh && chmod 0755 /opt/abaqera/finalize.sh \
 # A new lecture-recordings volume first mounted here takes this owner, so finalize.sh (uid 1000) can write to it
 # even before recordings-cleaner opens it up.
 && mkdir -p /recordings && chown s6:s6 /recordings

# Start-up diagnostics: "ABAQERA-CHECK OK|FAIL|WARN" lines in the jibri log say why recording would fail.
# The image uses s6-overlay v3 (no /etc/cont-init.d), so the check is an s6-rc oneshot that runs after Jibri's config.
COPY abaqera-check.sh /etc/s6-overlay/scripts/abaqera-check
RUN sed -i 's/\r$//' /etc/s6-overlay/scripts/abaqera-check \
 && chmod 0755 /etc/s6-overlay/scripts/abaqera-check \
 && mkdir -p /etc/s6-overlay/s6-rc.d/99-abaqera-check/dependencies.d \
 && echo oneshot > /etc/s6-overlay/s6-rc.d/99-abaqera-check/type \
 && echo /etc/s6-overlay/scripts/abaqera-check > /etc/s6-overlay/s6-rc.d/99-abaqera-check/up \
 && touch /etc/s6-overlay/s6-rc.d/99-abaqera-check/dependencies.d/01-config \
 && touch /etc/s6-overlay/s6-rc.d/user/contents.d/99-abaqera-check

# The image runs everything as the unprivileged "s6" user (uid 1000); keep it that way.
USER s6
