# Load test: how many students the lecture server carries

Goal: know, before a big lecture, how many participants one room and the whole VPS carry, and which resource runs out
first (bandwidth, JVB CPU, or the students' browsers). Run it at a quiet hour: it loads the live server.

## Tool

[jitsi-meet-torture](https://github.com/jitsi/jitsi-meet-torture) with its **Malleus** test: a Selenium Grid starts
many headless Chrome participants that join one or more rooms and send fake audio/video.

Each fake participant costs the **test machines** about 0.5 to 1 core and 0.5 to 1 GB RAM, so do not run the grid on the
lecture VPS. Use one or two rented machines (for 100 participants: about 50 to 100 cores in total, for example 3 to 4
machines with 16 to 32 cores, rented for a few hours) close to the students (same region).

## Preparation

1. **A token for the fake participants.** Guests are off, so every participant needs a JWT. Ask the Abaqera API side
   for a load-test token: a student token (not moderator) signed with `JWT_APP_SECRET`, valid a few hours, whose `room`
   claim matches the test rooms. Malleus names the rooms `<room-name-prefix><n>` (`loadtest0`, `loadtest1`, ...), so
   use `room: "*"` or one token per room. It is passed with `--jwt`.
2. **One real instructor** joins the room from a browser, shares a screen with a moving video and the camera on, so the
   test looks like a real lecture (one sender, many receivers).
3. Turn recording off in the dashboard for the test room, or leave it on once to measure Jibri's extra load.
4. Open the monitors below **before** starting.

## Run

```bash
git clone https://github.com/jitsi/jitsi-meet-torture && cd jitsi-meet-torture
# Selenium Grid: hub + Chrome nodes (docker-compose in the repo's resources, or selenium/hub + selenium/node-chrome)
./scripts/malleus.sh --help      # options of this version
./scripts/malleus.sh \
  --conferences=1 --participants=25 --senders=0 --audio-senders=0 \
  --duration=600 --join-delay=1000 --room-name-prefix=loadtest \
  --hub-url=http://<grid-host>:4444/wd/hub \
  --instance-url=https://meet.geniusesksa.com \
  --jwt=<load-test token> --headless
```

The real instructor joins `https://meet.geniusesksa.com/loadtest0` with their own token. `--senders=0` makes the fake students receive only, like real students with cameras off. Repeat three times:

| Step | Participants | Duration | Pass if |
|---|---|---|---|
| 1 | 25 | 10 min | everyone sees and hears the instructor, CPU and bandwidth far from the limit |
| 2 | 50 | 10 min | same, no participant drops |
| 3 | 100 | 15 min | same; this is the target size of one lecture room |

Stop and do not go further when a step fails. Then one extra run: **2 rooms x 50** to see two lectures at the same hour.
After the room test, repeat step 2 with 5 fake senders (`--senders=5`) to see the effect of `channelLastN = 4`.

## What to measure

| What | Where | Watch for |
|---|---|---|
| Outgoing bandwidth of the VPS | `nload` / `iftop` on the VPS, the provider's graph | Mbps per participant (expect 0.5 to 2), and the port's limit |
| JVB CPU and RAM | `docker stats` (jvb container), `htop` | CPU above about 70 % of the VPS |
| JVB's own numbers | `docker exec <jvb> sh -c 'curl -s localhost:8080/metrics \| grep -E "^jitsi_jvb_(current_endpoints\|conferences\|stress\|outgoing_bitrate\|incoming_bitrate\|outgoing_loss_fraction\|endpoints_ice_failed_total) "'` (private port, not public) | `current_endpoints` (participants), `conferences`, `stress` (above 0.8 = overloaded), `outgoing_bitrate` (bits/s), `outgoing_loss_fraction`, `endpoints_ice_failed_total` (people who could not connect media: should stay 0 with TURN). `localhost:8080/debug/stats` gives `load_management.state` (`NOT_OVERLOADED` / `OVERLOADED`) |
| API, website, database | their normal response times during the test | they share the VPS: they must not slow down |
| Quality on a real student device | one real laptop and one phone in the room | video freezes, audio cuts, join time |
| Jibri (if recording) | `docker stats` (jibri) | about 1 core and 2 to 3 GB per recording |

Write the results down per step: participants, Mbps out, JVB CPU %, `stress_level`, issues seen. The step where the
first resource reaches its limit is the server's capacity; it decides when phase 2 (separate JVB / Jibri servers)
becomes necessary.

## Clean-up

Stop the grid machines (they cost money per hour), delete the test room's recordings if any, and revoke the load-test token.
