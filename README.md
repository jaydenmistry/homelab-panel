<p align="center">
  <img src="docs/images/icon.png" width="96" alt="Homelab icon">
</p>

<h1 align="center">homelab-panel</h1>

<p align="center">
  <b>A wall-mounted status display for a multi-site homelab, running natively on a 2012 iPad mini.</b><br>
  Prometheus-backed. Zero-dependency API. Least-privilege remote actions. Built for iOS 8 on Linux.
</p>

<p align="center">
  <img alt="Objective-C" src="https://img.shields.io/badge/Objective--C-UIKit-0a84ff?logo=apple&logoColor=white">
  <img alt="iOS 8 armv7" src="https://img.shields.io/badge/iOS-8.0%2B%20·%20armv7-1c1c1e?logo=apple&logoColor=white">
  <img alt="Python" src="https://img.shields.io/badge/Python-3.13%20stdlib%20only-3776ab?logo=python&logoColor=white">
  <img alt="Prometheus" src="https://img.shields.io/badge/Prometheus-alerting-e6522c?logo=prometheus&logoColor=white">
  <img alt="Docker" src="https://img.shields.io/badge/Docker-Compose-2496ed?logo=docker&logoColor=white">
  <img alt="License" src="https://img.shields.io/badge/license-MIT-34c759">
</p>

<p align="center">
  <img src="docs/images/hero.png" alt="The panel on an iPad mini, light and dark themes" width="100%">
</p>

---

My homelab spans four machines in three places (a home server, an apartment box, a Proxmox VM in a
datacenter, and an Oracle Cloud ARM instance), all linked over Tailscale. **homelab-panel** turns
an old iPad mini into the one place I look to know whether all of it is healthy, and the place I
tap when something needs a nudge.

It reads everything from Prometheus, takes over the screen with a soft chime when something critical
breaks, and offers a handful of carefully fenced buttons for the things I'd otherwise SSH in to do.

> **Try it without a homelab:** `PANEL_DEMO=1` serves a made-up four-host lab with live-looking
> data. Every screenshot in this README is the real native app on real hardware, pointed at demo mode.

## Highlights

- **Native iPad app for iOS 8, built entirely on Linux.** Objective-C/UIKit compiled for armv7 with
  Theos and an LLVM iOS toolchain in Docker. No Mac, no Xcode. Apple-Home-style cards, smooth
  counting numbers, light/dark/auto theme by local sunrise and sunset, pull to refresh, swipe between hosts.
- **Kiosk-grade reliability.** A LaunchDaemon on the iPad watches a heartbeat and reopens the app
  after a crash, a reboot or two minutes in another app. Uptime Kuma alerts if the iPad itself goes quiet.
- **A Prometheus-to-JSON API with no dependencies.** About 600 lines of standard-library Python
  turn a few dozen PromQL queries into one versioned state document and push changes to clients by long-polling.
- **Alerting a human can read.** Prometheus rules are rewritten into sentences ("vault disk is
  failing"), ranked by severity, and summarized Home-app style. Critical alerts take over the screen,
  chime only during waking hours and repeat until acknowledged.
- **Remote actions with least privilege.** Pause Pi-hole, re-run jobs, restart a container only while
  Docker reports it unhealthy. Every path is fixed, confirmed, logged and sent to Discord. The web-facing
  container can't execute anything.
- **Metrics without the Docker socket.** Per-container CPU, memory and health, backup freshness,
  pending updates, Tailscale path quality, a WAN probe and hardware facts come from one textfile
  collector script, with no cAdvisor and no privileged socket mounts.
- **Eight themes, native and web.** Beyond the classic cards: an instrument cluster, a split-flap
  departure board, northern lights that change colour with the lab's health, a server rack with
  load-driven LEDs, a live window onto the real sky and weather, pixel art, and a dim bedside clock.
  Pick one in Settings; the browser version follows the same choice.
- **One codebase, many sites.** Everything specific to a lab lives in three small JSON files, so the
  same code runs on all four hosts.

## Screenshots

| Overview, light | Overview, dark |
|:---:|:---:|
| <img src="docs/images/overview-light.png" width="420"> | <img src="docs/images/overview-dark.png" width="420"> |
| **Host detail**: storage, raw SMART counters, backups, apps, hardware | **Actions**: confirmed, logged, and only what's allowed |
| <img src="docs/images/host-page.png" width="420"> | <img src="docs/images/actions.png" width="420"> |
| **Alerts**: what's wrong now, and when things started and ended | **Critical takeover**: full screen, full brightness, soft chime |
| <img src="docs/images/alerts.png" width="420"> | <img src="docs/images/critical-takeover.png" width="420"> |

## Themes

Settings → Theme switches the whole panel, including the tab bar and every sheet, which take on the
theme's palette. The choice is saved on the server, so the web page switches with it. Everything
moves with Core Animation and pre-drawn art, and stops while a sheet covers the overview, so the
A5 stays cool.

| | |
|:---:|:---:|
| **Classic**: the original cards, light, dark or by the sun | **Instrument Cluster**: a gauge pod per host (CPU is the tachometer, with a redline and a self-test sweep), warning lights for services, a trip computer cycling the alerts |
| <img src="docs/images/themes/classic.jpg" width="420"> | <img src="docs/images/themes/cluster.jpg" width="420"> |
| **Departure Board**: split-flap cells that really flip, hosts "ON TIME" or "DELAYED", alerts scrolling past on an LED notice ticker | **Aurora**: northern lights that drift and breathe, green when all is well, amber with warnings, red when something is down |
| <img src="docs/images/themes/departures.jpg" width="420"> | <img src="docs/images/themes/aurora.jpg" width="420"> |
| **Server Rack**: a VFD clock, an LCD per server, drive LEDs that blink with real CPU load, a fault light on the failing disk, the chips as patch-panel ports | **Live Window**: the sky right now, from the real sunrise, sunset and weather: sun or moon (in its phase), clouds, rain, snow, fog, lightning |
| <img src="docs/images/themes/rack.jpg" width="420"> | <img src="docs/images/themes/window.jpg" width="420"> |
| **Pixel Art**: a 256×192 scene at 4× (pixel-exact on the non-Retina mini); each host is a little server that smiles, sweats, panics or sleeps | **Bedside**: a dim red clock that only speaks up when something is wrong; the tab bar fades away |
| <img src="docs/images/themes/pixel.png" width="420"> | <img src="docs/images/themes/bedside.jpg" width="420"> |

Try them without changing anything: `homelab://theme/<name>?preview` on the iPad (`homelab://theme/live`
ends it), or `?style=<name>` on the web page. Live Window takes `homelab://debug?wx=<WMO code>&hour=<0-24>`
(`?wx=` and `&hour=` on the web) to show other weather and times of day.

## Architecture

```mermaid
flowchart LR
  subgraph Hosts["Every host (home · apartment · datacenter · cloud)"]
    NE["node_exporter<br/>:9100"]
    SE["smartctl_exporter<br/>:9633"]
    TF["textfile-metrics.py<br/>(cron, 1 min)"]
    KU["Uptime Kuma<br/>/metrics"]
    PR["panel-remote.sh<br/>(forced command)"]
    TF -- "*.prom" --> NE
  end

  subgraph Panel["Panel host"]
    P[("Prometheus<br/>30-day TSDB<br/>+ alert rules")]
    G["Grafana"]
    API["panel.py<br/>JSON API · long-poll"]
    Q[/"action queue<br/>(files)"/]
    RUN["panel-runner.py<br/>(fixed action list)"]
  end

  IPAD["iPad mini · iOS 8<br/>Homelab.app"]
  WEB["Any browser<br/>(ES5 web panel)"]
  DISCORD["Discord"]

  NE & SE & KU -- "scrape over Tailscale" --> P
  P --> G
  P -- "PromQL" --> API
  API <-- "LAN · long-poll" --> IPAD
  API --> WEB
  API -- "write request" --> Q --> RUN
  RUN -- "restricted SSH key" --> PR
  RUN --> DISCORD
```

**Data path.** Exporters on every host listen only on their Tailscale address. Prometheus scrapes
them plus each site's Uptime Kuma, and evaluates the alert rules. `panel.py` rebuilds one state
document every 15 seconds and hashes it, so clients can wait on `/api/events?v=<hash>` and refetch only
when something actually changed.

**Action path.** The API container has no Docker socket, no SSH keys and no shell access. It can only
drop a request file into a queue. A host-side runner checks each request against a fixed list, runs it,
and reaches other hosts with an SSH key that `authorized_keys` pins to one script:
`restrict,from="<panel-host>",command="panel-remote.sh"`. That script lists unhealthy containers, or
restarts one if and only if Docker still marks it unhealthy at that moment.

## Engineering notes

A few problems that turned out more interesting than expected:

- **Shipping armv7 binaries from a modern Linux toolchain.** Today's `ld64` can't link against the
  iOS 9.3 SDK's v1 `.tbd` stubs, and the newest SDKs no longer stub 32-bit ARM. The sweet spot is the iOS 12.4 SDK
  (v3 stubs that still list `armv7`) with `-miphoneos-version-min=8.0`. The whole build is one Docker
  image and one `build.sh`, including the icon (rendered from HTML), the chime (synthesized from a
  stdlib-only Python script) and the fonts.
- **Fonts iOS 8 can actually use.** iOS 8 can't use variable fonts, and every weight needs a distinct
  PostScript name. `fonts/make_fonts.py` instances any variable font (Inter here) at five weights,
  picks text or display optical sizes, subsets to Latin (~44 KB each) and renames the faces.
- **Alerts that don't cry wolf.** Raw SMART attributes are alerted on (pending, offline-uncorrectable,
  reallocated) because drives keep reporting "PASSED" while dying. A known-garbage counter that USB
  bridges emit is excluded. "Internet down" fires only when the home server can't reach out **and** an
  outside Kuma can't reach in. Kuma group monitors are ignored because they only echo their children.
- **Honest monitoring of the monitor.** `/healthz` fails if the state hasn't been rebuilt from
  Prometheus in two minutes, `/api/runner/health` if the runner stops reporting, `/api/ipad` if the
  iPad hasn't checked in for 15 minutes. Uptime Kuma watches all three, from inside the site and from the cloud.
- **Old Safari, still supported.** The web panel is hand-written ES5 with XHR long-polling and no grid
  or fetch, so it runs in iOS 8 Safari as a home-screen web app and in any modern browser. Its themes
  (`server/themes.js`) are drawn at the iPad's 1024×710 and scaled to fit any window.
- **Themes on a 2012 GPU.** Each theme draws its art once (gauge faces, brushed faceplates, aurora
  curtains rendered at half size so scaling softens them, split-flap glyphs shared by every cell) and
  lets Core Animation do the motion on the render server, so the CPU is idle between data updates.
  The pixel theme renders a 256×192 bitmap at 4 fps and lets nearest-neighbour scaling do the rest.
  A 5×7 dot-matrix font, drawn from bitmaps, serves the LCDs, the VFD, the LED ticker and the pixel text.

## Try it

**Demo mode** needs nothing but Docker:

```bash
git clone https://github.com/jaydenmistry/homelab-panel && cd homelab-panel
docker run --rm -p 8099:8099 -e PANEL_DEMO=1 -v "$PWD/server:/app:ro" -v "$PWD/fonts:/fonts:ro" \
  -e PANEL_FONTS=/fonts python:3.13-alpine python /app/panel.py
# open http://localhost:8099   ·   /api/demo?scenario=critical shows an outage
```

To point an installed iPad app at any server: `homelab://server?url=http://<host>:8099`.

## Running it for real

1. **Exporters on every host.** Copy `metrics/`, set `EXPORTER_IP` to the host's Tailscale/VPN address,
   list your disks in `metrics/compose.yml`, run `docker compose up -d`, and add a cron entry for
   `metrics/textfile-metrics.py` (`--tailscale`, plus `--wan` on the main site). Backup checks are
   declared in `metrics/backups.json` (see the example).
2. **Prometheus + Grafana.** Edit `monitoring/prometheus/prometheus.yml`: targets, a `host` label per
   machine, and Kuma API keys in `monitoring/secrets/`. Then `docker compose up -d` in `monitoring/`.
3. **Panel API.** `cp server/panel.example.json server/panel.json`, describe your hosts (ids match the
   `host` labels), set `PANEL_LAN_IP`, `PANEL_IPAD_IP` and your location, and run `docker compose up -d` in `server/`.
4. **Actions (optional).** `cp runner/runner.example.json runner/runner.json` and run the runner from cron
   under `flock`. For remote restarts, create a dedicated key and add the single restricted
   `authorized_keys` line shown in `runner/panel-remote.sh` on each host.
5. **iPad app.** On a jailbroken iPad with OpenSSH, dpkg and uikittools:
   `PANEL_URL=http://<lan-ip>:8099 IPAD_SSH=root@<ipad-ip> ios/build.sh`. Use `FONTS_DIR=` to bundle a different font.

## Security model

| Boundary | Control |
|---|---|
| iPad ↔ API | Plain HTTP on the LAN only (iOS 8 can't do modern TLS). Browsers go through a reverse proxy with SSO. |
| Who can act | Actions: only `PANEL_IPAD_IP`. Settings (theme, style, mute): any device on `PANEL_LAN_NET`, which defaults to the iPad's /24. Both must connect directly (no `X-Forwarded-For`). If `PANEL_PROXY` names a reverse proxy with its own login (Traefik + Authelia), settings also work for anyone logged in there, by its `Remote-User` header. Every change needs an `X-Panel` header. Everyone else gets `403`. |
| What can run | A fixed list in `runner.json`. Requests are files, not commands. Every action is confirmed in the UI, logged and posted to Discord. |
| Remote hosts | A dedicated key limited to one script: no shell, no PTY, no port forwarding, accepted only from the panel host. The runner uses `ssh -F /dev/null`, so personal keys are never offered. |
| Containers | No container mounts the Docker socket. The API container is read-only except for its data directory. |

## Repository layout

```
server/      panel.py (API), demo.py, index.html (ES5 web panel), themes.js (its themes), compose.yml, panel.example.json
runner/      panel-runner.py (host-side executor), panel-remote.sh (forced-command target), runner.example.json
metrics/     textfile-metrics.py, exporters compose.yml, backups.example.json
monitoring/  Prometheus config + alert rules, Grafana provisioning, compose.yml
ios/         Homelab.app (Objective-C/UIKit; themes in HLSkin*.m), kiosk LaunchDaemon, Theos build image, build.sh, icon + chime generators
fonts/       make_fonts.py and Inter cut into five static weights (SIL OFL)
```

## Roadmap

- Portrait layout
- Grafana dashboards shipped with the repo
- Pi-hole query and block-rate chips

## License

MIT for the code. Inter is under the SIL Open Font License 1.1 (`fonts/OFL.txt`).
If you swap in another font with `make_fonts.py`, check that its license allows bundling it.
