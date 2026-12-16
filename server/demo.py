"""Demo mode (PANEL_DEMO=1): a made-up four-host homelab with live-looking numbers.

Lets you try the web panel and the iPad app without Prometheus or any servers, and is
what the README screenshots use. Actions are simulated: they "run" for a moment and succeed.
GET /api/demo?scenario=normal|critical switches between a calm lab and an outage.
"""
import math, random, time
from datetime import datetime, timedelta, timezone

SCENARIO = {"name": "normal"}

HOSTS = [
    dict(id="atlas", title="atlas", subtitle="Home · Mini PC", cpu=14, ram=46, temp=52, disk=None, up=19.4,
         apps=(38, 38), ts="local", machine="Intel NUC 12 Pro (NUC12WSHi5)", cpu_model="Intel Core i5-1240P · 16 threads",
         mem="32 GB", net="2.5 Gb/s", firmware="Intel WSADL357", os="Ubuntu 24.04.1 LTS",
         drives=["Samsung SSD 990 PRO 1TB · 1000 GB NVMe", "WD Red Plus 8TB · 8001 GB USB"]),
    dict(id="vault", title="vault", subtitle="Closet · NAS", cpu=6, ram=31, temp=41, disk=None, up=41.2,
         apps=(14, 14), ts="direct", machine="Dell OptiPlex 7080 Micro",
         cpu_model="Intel Core i5-10500T · 12 threads", mem="16 GB", net="1 Gb/s", firmware="Dell 1.24.0",
         os="Ubuntu 24.04.1 LTS", drives=["WD Red SN700 500GB · 500 GB NVMe", "Seagate IronWolf 4TB · 4001 GB SATA",
                                          "Seagate IronWolf 4TB · 4001 GB SATA"]),
    dict(id="forge", title="forge", subtitle="Datacenter · Proxmox VM", cpu=22, ram=38, temp=None, disk=44, up=12.7,
         apps=(21, 21), ts="direct", machine="Proxmox VM", cpu_model="AMD EPYC 7302P · 16 vCPU", mem="64 GB",
         net="10 Gb/s", firmware=None, os="Ubuntu 24.04.1 LTS", drives=["virtual disk · 512 GB virtual"]),
    dict(id="orbit", title="orbit", subtitle="Cloud · ARM VM", cpu=4, ram=19, temp=None, disk=33, up=63.9,
         apps=(9, 9), ts="direct", machine="Oracle Cloud VM.Standard.A1.Flex", cpu_model="ARM Neoverse-N1 · 4 vCPU",
         mem="24 GB", net="4 Gb/s", firmware=None, os="Ubuntu 24.04.1 LTS", drives=["virtual disk · 200 GB virtual"]),
]
APPS = {
    "atlas": ["traefik", "authelia", "jellyfin", "immich-server", "immich-ml", "vaultwarden", "pihole", "uptime-kuma",
              "prometheus", "grafana", "panel", "home-assistant", "paperless", "postgres", "redis", "sonarr", "radarr",
              "prowlarr", "qbittorrent", "gluetun", "node-exporter", "smartctl-exporter", "portainer", "cloudflared"],
    "vault": ["minio", "restic-server", "syncthing", "pihole", "traefik", "node-exporter", "smartctl-exporter",
              "uptime-kuma", "samba", "scrutiny", "portainer-agent", "unbound", "authelia", "cloudflared"],
    "forge": ["gitea", "gitea-runner", "drone", "postgres", "redis", "minecraft", "pterodactyl", "traefik", "pihole",
              "uptime-kuma", "node-exporter", "outline", "stirling-pdf", "authelia", "wikijs", "n8n", "ollama",
              "open-webui", "searxng", "portainer-agent", "unbound"],
    "orbit": ["traefik", "pihole", "uptime-kuma", "authelia", "headscale", "node-exporter", "restic-server",
              "whoami", "cloudflared"],
}


def wave(base, amp, period, phase=0.0):
    t = time.time()
    return max(0.5, base + amp * math.sin(2 * math.pi * t / period + phase) + random.uniform(-amp / 4, amp / 4))


def iso(dt):
    return dt.isoformat(timespec="seconds").replace("+00:00", "Z")


def alerts():
    now = datetime.now(timezone.utc)
    al = [{"severity": "warning", "host": "vault", "name": "SmartAttributesBad",
           "text": "vault disk has reallocated sectors", "since": iso(now - timedelta(hours=5, minutes=12))},
          {"severity": "warning", "host": "atlas", "name": "BackupStale",
           "text": "atlas backup is late (offsite)", "since": iso(now - timedelta(hours=2, minutes=40))}]
    if SCENARIO["name"] == "critical":
        al.insert(0, {"severity": "critical", "host": "forge", "name": "HostUnreachable",
                      "text": "forge is unreachable", "since": iso(now - timedelta(minutes=4))})
        al.insert(1, {"severity": "critical", "host": "atlas", "name": "KeyAppDown",
                      "text": "Vaultwarden is down", "since": iso(now - timedelta(minutes=3))})
    return al


def state(settings, sun, theme, tz, place):
    now = datetime.now(timezone.utc)
    al = alerts()
    hosts = []
    for i, h in enumerate(HOSTS):
        mine = [a for a in al if a["host"] == h["id"]]
        crit = sum(a["severity"] == "critical" for a in mine)
        reachable = not (SCENARIO["name"] == "critical" and h["id"] == "forge")
        hosts.append({
            "id": h["id"], "title": h["title"], "subtitle": h["subtitle"],
            "state": "crit" if crit or not reachable else ("warn" if mine else "ok"),
            "reachable": reachable, "critical": crit, "warnings": len(mine) - crit,
            "uptime_s": int(h["up"] * 86400 + time.time() % 86400),
            "cpu": round(wave(h["cpu"], h["cpu"] * 0.35, 90, i), 1), "ram": round(wave(h["ram"], 1.5, 300, i), 1),
            "temp_c": round(wave(h["temp"], 2.5, 120, i), 1) if h["temp"] else None,
            "disk": h["disk"] or 61, "apps_running": h["apps"][0], "apps_total": h["apps"][1], "apps_unhealthy": 0,
            "tailscale": h["ts"], "cpu_24h": [], "top_alert": mine[0]["text"] if mine else None,
        })
    crit = [a for a in al if a["severity"] == "critical"]
    lead = al[0]
    return {
        "summary": {"level": lead["severity"], "title": lead["text"], "more": [a["text"] for a in al[1:3]],
                    "extra": max(0, len(al) - 3),
                    "line": f"{sum(h['reachable'] for h in hosts)} of 4 hosts online · "
                            f"{142 - 3 * len(crit)}/142 monitors up"},
        "critical": bool(crit), "hosts": hosts, "alerts": al,
        "chips": [{"id": "internet", "label": "Internet", "state": "ok"},
                  {"id": "vpn", "label": "VPN", "state": "ok"},
                  {"id": "dns", "label": "Pi-hole ×4", "state": "ok"},
                  {"id": "tailscale", "label": "Tailscale · all direct", "state": "ok"},
                  {"id": "backups", "label": "Backups · oldest 27 h", "state": "warn"}],
        "settings": settings,
        "weather": {"temp_f": 68, "code": 2, "is_day": 1 if theme == "light" else 0, "text": "Partly cloudy",
                    "hi": 72, "lo": 55, "place": place},
        "sun": sun, "chime_hours": [8, 23],
        "v": f"demo-{SCENARIO['name']}-{int(time.time() // 5)}", "generated_at": iso(now), "theme": theme, "tz": tz,
    }


def host(hid):
    h = next((x for x in HOSTS if x["id"] == hid), None)
    if not h:
        return None
    random.seed(hid)
    apps = APPS[hid]
    containers = sorted(({"name": n, "running": True, "cpu": round(random.uniform(0, 1) ** 3 * 18, 1),
                          "mem_mb": int(random.uniform(20, 900)), "health": "healthy"} for n in apps),
                        key=lambda c: -c["cpu"])
    random.seed()
    disks = {"atlas": [("/", 512, 38), ("/data", 7801, 64)], "vault": [("/", 480, 22), ("/mnt/pool", 7451, 71)],
             "forge": [("/", 512, 44)], "orbit": [("/", 200, 33)]}[hid]
    smart = {"atlas": [("nvme-Samsung_SSD_990_PRO_1TB", 38, {}), ("usb-WD_Red_Plus_8TB", 34, {})],
             "vault": [("nvme-WD_Red_SN700_500GB", 36, {}), ("ata-ST4000VN008_IronWolf_A", 33, {}),
                       ("ata-ST4000VN008_IronWolf_B", 34, {"Reallocated_Sector_Ct": 8})]}.get(hid, [])
    rows = [["Machine", h["machine"]], ["CPU", h["cpu_model"]], ["Memory", h["mem"]]]
    rows += [["Drive", d] for d in h["drives"]] + [["Network", h["net"]]]
    if h["firmware"]:
        rows.append(["Firmware", h["firmware"]])
    rows.append(["OS", h["os"]])
    backups = {"atlas": [("offsite", 27.3), ("photos", 3.1)], "vault": [("offsite", 6.4)],
               "forge": [("offsite", 5.9)], "orbit": [("offsite", 4.2)]}[hid]
    return {"id": hid, "hardware": rows,
            "disks": [{"mount": m, "size_gb": s, "used_pct": u, "readonly": False} for m, s, u in disks],
            "smart": [{"device": d, "passed": True, "temp_c": t, "bad": b} for d, t, b in smart],
            "containers": containers,
            "monitors": {"up": len(apps) + 6, "total": len(apps) + 6, "down": []},
            "backups": [{"job": j, "age_h": a} for j, a in backups],
            "apt_upgradable": {"atlas": 3, "vault": 0, "forge": 12, "orbit": 1}[hid],
            "reboot_required": hid == "forge", "kernel": "6.8.0-49-generic",
            "alerts": [a for a in alerts() if a["host"] == hid]}


def history():
    now = datetime.now(timezone.utc)
    ev = [("resolved", "warning", "atlas", "Tailscale to orbit is relayed", 1.2),
          ("started", "warning", "atlas", "atlas backup is late (offsite)", 2.7),
          ("resolved", "critical", "vault", "vault is unreachable", 9.5),
          ("started", "critical", "vault", "vault is unreachable", 9.9),
          ("started", "warning", "vault", "vault disk has reallocated sectors", 5.2),
          ("resolved", "warning", "forge", "forge / is almost full", 26.0)]
    return {"active": alerts(),
            "history": [{"ts": iso(now - timedelta(hours=a)), "event": e, "severity": s, "host": h, "text": t,
                         "since": iso(now - timedelta(hours=a))} for e, s, h, t, a in ev]}


_actions = {}
_recent = [{"ts": iso(datetime.now(timezone.utc) - timedelta(hours=3)), "what": "Run DNS sync", "status": "ok"},
           {"ts": iso(datetime.now(timezone.utc) - timedelta(days=1)), "what": "Restart immich-ml on atlas",
            "status": "ok"}]


def actions():
    return {"runner": True, "checked": iso(datetime.now(timezone.utc)), "piholes": 4, "pause_min": 5,
            "restart_hosts": {h["id"]: True for h in HOSTS},
            "jobs": [{"id": "dns-sync", "label": "DNS sync"}, {"id": "music-sync", "label": "Music sync"},
                     {"id": "checks", "label": "Mount + backup checks"}],
            "restarts": [{"host": "atlas", "name": "immich-ml"}] if SCENARIO["name"] == "normal" else [],
            "recent": list(reversed(_recent[-15:])), "can_act": True}


def enqueue(body, rid):
    a = body.get("action")
    what = {"pihole-pause": "Pause Pi-hole blocking for 5 min", "pihole-resume": "Resume Pi-hole blocking",
            "run": f"Run {body.get('job')}", "restart": f"Restart {body.get('name')} on {body.get('host')}"}.get(a)
    if not what:
        return None
    _actions[rid] = {"id": rid, "what": what, "t": time.time()}
    return rid


def result(rid):
    a = _actions.get(rid)
    if not a:
        return {"status": "queued"}
    if time.time() - a["t"] < 2.5:
        return {"id": rid, "status": "running", "what": a["what"]}
    if not a.get("done"):
        a["done"] = True
        _recent.append({"ts": iso(datetime.now(timezone.utc)), "what": a["what"], "status": "ok"})
    return {"id": rid, "status": "ok", "what": a["what"], "output": "done (demo)"}
