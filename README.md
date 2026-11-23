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
