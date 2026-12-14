# homelab-panel

A desk status panel for a small homelab, built for an old jailbroken iPad mini (iOS 8, armv7).
It shows every server at a glance (CPU, RAM, temperature or disk, uptime, apps), takes over the
screen with a soft chime when something critical breaks, and has a few safe buttons for the
things you'd otherwise SSH in for.

- **Native iPad app** (Objective-C/UIKit, built on Linux with Theos in Docker): Apple-Home-style
  cards, light/dark/auto theme by sunrise and sunset, smooth counting numbers, pull to refresh,
  swipe between hosts, auto-return to the overview, brightness per theme, kiosk keeper.
- **Web panel** that still runs in iOS 8 Safari (ES5 only), for any browser.
- **Panel API**: one small stdlib-only Python service that turns Prometheus into a single JSON state
  and pushes changes with long-polling.
- **Actions** with confirmation and an audit log: pause Pi-hole, run a fixed list of jobs, restart
  a container *only while Docker marks it unhealthy*.

## How it fits together

```
 every host                         panel host                                  iPad
 ─────────────────────              ─────────────────────────────────────       ───────────────
 node_exporter      :9100 ─┐        Prometheus (30 d) ── alerts.yml
 smartctl_exporter  :9633 ─┼──────▶     │                                       Homelab.app
 textfile-metrics.py (cron)┘            ▼                                        (or the web page)
 Uptime Kuma /metrics ──────────▶ panel.py  :8099  ◀── long-poll / JSON ───────  LAN only
                                        │  queue/ (files)
 panel-remote.sh  ◀── restricted ssh ── panel-runner.py (cron + flock) ──▶ Pi-hole API, scripts
```

- `metrics/`: exporters for every host, plus `textfile-metrics.py`, which adds per-container
  CPU/RAM/health (from `docker stats`, so no cAdvisor and no Docker socket in a container),
  backup freshness, pending updates, reboot-required, Tailscale direct/relayed, a WAN ping and
  the CPU model.
- `monitoring/`: Prometheus + Grafana, scrape config and alert rules. Critical alerts (host
  down, DNS/proxy/WAN/VPN down, key apps down) take over the panel; warnings stay on the cards.
- `server/`: `panel.py` (API) and `index.html` (web panel). Hosts are configured in `panel.json`.
- `runner/`: `panel-runner.py` executes queued actions on the host; `panel-remote.sh` is the
  only thing its SSH key may run on other hosts.
- `ios/`: the app, its Theos build image and `build.sh`.
- `fonts/`: Inter cut into five static weights (iOS 8 can't use variable fonts).

## Setup

1. **Exporters on every host.** Copy `metrics/`, set `EXPORTER_IP` to that host's Tailscale/VPN
   IP, list your disks in `compose.yml`, and `docker compose up -d`. Add a cron line:
   `* * * * * TEXTFILE_DIR=/path/to/metrics/textfile TS_PEERS=nas,vm-1 /path/to/metrics/textfile-metrics.py --tailscale`
   (`--wan` on the main host). Optional: `backups.json` from `backups.example.json`.
2. **Prometheus + Grafana.** Edit `monitoring/prometheus/prometheus.yml` (targets and a `host`
   label per host), put Kuma API keys in `monitoring/secrets/kuma-<host>.key`, then
   `docker compose up -d` in `monitoring/`.
3. **Panel API.** `cp server/panel.example.json server/panel.json`, edit the hosts (ids must
   match the `host` labels), then set `PANEL_LAN_IP`, `PANEL_IPAD_IP` and your location in
   `.env` and `docker compose up -d` in `server/`. Open `http://<lan-ip>:8099`.
4. **Actions (optional).** `cp runner/runner.example.json runner/runner.json`, edit it, and add
   `* * * * * flock -n /tmp/panel-runner.lock /path/to/runner/panel-runner.py >> ~/panel-runner.log 2>&1`.
   For restarts on other hosts, create a key just for this (`ssh-keygen -t ed25519 -f ~/.ssh/id_panel_runner`)
   and on each host add one line to `~/.ssh/authorized_keys`:
   `restrict,from="<panel-host-ip>",command="/path/to/panel-remote.sh" ssh-ed25519 AAAA... panel-runner`
5. **iPad app.** Needs a jailbroken iPad with OpenSSH, dpkg and uikittools. Then
   `PANEL_URL=http://<lan-ip>:8099 IPAD_SSH=root@<ipad-ip> ios/build.sh`.

## Security model

- The iPad talks plain HTTP on the LAN because iOS 8 can't do modern TLS. Everything else
  (browsers, Grafana, Prometheus) should go through your reverse proxy with SSO.
- Only `PANEL_IPAD_IP`, connecting directly (no `X-Forwarded-For`) and sending `X-Panel: 1`, can
  change settings or queue actions. Anything else gets 403.
- The panel container has no Docker socket and no SSH keys; it only writes request files.
  The runner accepts a fixed list of actions and re-checks every restart target on the host.
- The runner's SSH key can't open a shell, a PTY or a port forward, is accepted only from the
  panel host, and can only list or restart *unhealthy* containers. The runner uses `-F /dev/null`
  so your normal SSH config and keys are never offered.

## The iPad app

- Overview: clock, date and weather, a one-line summary led by the worst problem, a card per
  host, and chips for internet, VPN, DNS, Tailscale and backups.
- Tap a card for the host page: issues, storage, drive health (raw SMART counters, not just
  PASSED), monitors, backups, updates, every app with CPU/RAM, and hardware. Swipe left and
  right to change host, pull down to close.
- Alerts (now + history), Actions, and Settings (theme, brightness per theme, chime on/off,
  test chime). Critical alerts go full screen at full brightness and chime between 8:00 and 23:00,
  repeating every 15 minutes until acknowledged.
- A LaunchDaemon reopens the app if it hasn't been on screen for 2 minutes (after a reboot,
  a crash, or someone leaving it in another app). Turn it off with
  `touch /var/mobile/Library/Caches/com.homelab.panel.keeper-off`.
- `homelab://open/<alerts|actions|settings|host/ID>` and `homelab://snapshot` (writes a PNG of
  the screen to the app's Caches) help with remote checks over SSH (`uiopen`).

Build notes: the app targets iOS 8 / armv7 with the iOS 12.4 SDK (its `.tbd` stubs still list
armv7 and link with modern ld64; the 9.3 SDK's don't). The Docker image bundles L1ghtmann's
Linux iOS toolchain, Theos and the SDKs.

## Fonts

The repo ships Inter (SIL Open Font License, `fonts/OFL.txt`). To use another variable font,
for example your own copy of SF Pro, run `fonts/make_fonts.py <font.ttf> fonts/` before
building. Don't commit fonts you aren't allowed to redistribute.

## License

MIT for the code (see `LICENSE`). Inter is under the SIL OFL 1.1.
