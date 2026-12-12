# Jitsi's Prosody plus the academy's attendance module (who entered and left each lecture, sent to the Abaqera API).
# Keep the tag equal to JITSI_TAG and to the main Dockerfile (not an ARG on purpose: Coolify's Dockerfile mode breaks
# ARG-before-FROM). The module goes next to Jitsi's own plugins: /prosody-plugins-custom is a volume that would hide it.
FROM ghcr.io/jitsi/prosody:stable-11509-2

COPY mod_abaqera_presence.lua /prosody-plugins/mod_abaqera_presence.lua
