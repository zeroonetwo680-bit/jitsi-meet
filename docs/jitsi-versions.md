# Jitsi backend versions

## What is pinned

| Where | Value |
|---|---|
| `docker-compose.yml`: jicofo, jvb | `ghcr.io/jitsi/<service>:${JITSI_TAG:-stable-11509-2}` |
| `.env.example` | `JITSI_TAG=stable-11509-2` |
| `Dockerfile` (web) | `FROM ghcr.io/jitsi/web:stable-11509-2` |
| `docker/jibri/Dockerfile` | `FROM ghcr.io/jitsi/jibri:stable-11509-2` |
| `docker/prosody/Dockerfile` | `FROM ghcr.io/jitsi/prosody:stable-11509-2` |
| `docker/coturn/Dockerfile` | `FROM coturn/coturn:4.19.2-r0-alpine`, acme.sh `3.1.7` |

## Why this release

* This fork's upstream base is jitsi-meet `eed5a1d91` (2026-11-08). Upstream's release tag `stable/jitsi-meet_11509`
  (`c5bf994`, 2026-11-12) contains it (88 commits ahead, 0 behind); the previous one, `stable/jitsi-meet_11248`, is
  317 commits older. So the backend that matches the frontend is docker-jitsi-meet **`stable-11509`**, and `-2`
  (2026-12-03) is its latest patch release (fixes only, same jitsi-meet 11509).
* **Registry:** since `stable-11146` the images are published to `ghcr.io/jitsi`. Docker Hub's `jitsi/*` stopped
  updating in June 2026: `jitsi/web:stable` there is still `stable-11031`. The old `stable` tag therefore never moved,
  and the live server has been running a June backend under a November frontend.

## What changed between the old images (11031) and 11509, and how the compose handles it

| Change upstream | Handled by |
|---|---|
| Containers run as uid 1000 (`s6`), s6-overlay v3 (no `/etc/cont-init.d`) | Jibri start-up check moved to an s6-rc oneshot; Jibri image ends with `USER s6` |
| Web listens on 8000 instead of 80 | `SERVICE_FQDN_WEB_8000`; Coolify must proxy to 8000 (see the owner checklist) |
| Prosody data in `/var/lib/prosody`, must be writable by uid 1000 | New volumes `prosody-cfg` and `prosody-data`; the old root-owned `prosody-config` is no longer used (JWT users have no stored accounts; service accounts are re-registered from the env) |
| Jibri: PulseAudio, no `SYS_ADMIN`, no `/dev/snd`, storage in `/storage` | `jibri-storage:/storage`, `JIBRI_RECORDING_DIR=/storage/recordings`; `cap_add`/`devices` removed |

### Found by running the whole stack locally (2026-12-07), fixed in the compose

* **Every token holder became moderator.** With `ENABLE_AUTH=1` + `AUTH_TYPE=jwt` jicofo turns on its own
  authentication, and jicofo grants owner to every authenticated participant (with JWT: everyone). `ENABLE_AUTO_OWNER=false`
  does not cover this. Now `JICOFO_ENABLE_AUTH=0`: prosody still rejects anyone without a valid token, and the only
  source of moderator rights is `token_affiliation`. Verified: instructor token -> moderator, student token -> participant.
  The same template logic exists in 11031, so the live server most likely has this bug today.
* **Recording could never start.** The compose set `XMPP_RECORDER_DOMAIN`, a legacy name only Jibri and the account
  set-up still read; prosody, jicofo and the web config use `XMPP_HIDDEN_DOMAIN` (default `hidden.meet.jitsi`). Jibri
  logged in as `recorder@recorder.meet.jitsi`, a domain prosody does not serve. Now `XMPP_HIDDEN_DOMAIN: hidden.meet.jitsi`.
  Verified: auto-record starts, stop runs `finalize.sh`, the files land in the `lecture-recordings` volume as uid 1000.
* The test setup (HTTP on 8000, relative BOSH, Jibri sharing web's network) is local only; the committed compose is
  what Coolify runs.

The old volumes `prosody-config` and `jibri-recordings` stay on the disk until removed by hand; delete them once the new
stack works (`docker volume ls | grep -E 'prosody-config|jibri-recordings'`).

## Upgrading later

1. Pick the docker-jitsi-meet release whose jitsi-meet version contains the fork's new upstream base
   (`gh release list -R jitsi/docker-jitsi-meet`, then compare `stable/jitsi-meet_<N>` with the merge base).
2. Change the tag in all four places above in one commit, read that release's notes for breaking changes.
3. Redeploy, then run the checks in [phase-1-owner-checklist.md](phase-1-owner-checklist.md), section 5.

Rollback: revert that commit and redeploy (for this upgrade also re-check that Coolify proxies the web service to port 80).
