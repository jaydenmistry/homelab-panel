#!/usr/bin/env python3
"""Homelab status panel API (feeds the iPad app and the ES5 web page).

Standard library only. Every REFRESH seconds it asks Prometheus for everything
the panel shows, builds one JSON state, and wakes long-poll clients when it
changes. Hosts and labels come from panel.json (see panel.example.json).

  GET  /                 interim ES5 page for iOS 8 Safari (index.html, with its themes in themes.js)
  GET  /api/state        overview: clock/theme/weather, summary, host cards, chips, alerts
  GET  /api/host/<id>    detail for one host (disks, SMART, containers, monitors, backups)
  GET  /api/events?v=X   long-poll: returns {"v": new} as soon as the state differs from X (max 25 s)
  GET  /api/refresh      rebuild now and return the new state (pull to refresh)
  GET  /api/history      active alerts + started/resolved history
  GET  /api/actions      what the panel may run right now (see runner/)
  POST /api/action       queue an action      (only from PANEL_IPAD_IP)
  POST /api/settings     theme / style / mute        (from PANEL_LAN_NET, or logged in through PANEL_PROXY)
  GET  /api/ipad         200 if the panel iPad checked in within PANEL_IPAD_STALE s, else 503 (for Uptime Kuma)
  GET  /api/runner/health  200 if the action runner reported in the last 10 min, else 503
  GET  /healthz          200 if the state was rebuilt from Prometheus in the last 2 min, else 503

PANEL_DEMO=1 serves a made-up homelab instead (demo.py): no Prometheus or config needed.
"""
import hashlib, ipaddress, json, math, os, re, secrets, socket, threading, time, urllib.parse, urllib.request
from datetime import datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from zoneinfo import ZoneInfo

PROM = os.environ.get("PROM_URL", "http://prometheus:9090")
TZ = ZoneInfo(os.environ.get("TZ", "America/New_York"))
LAT, LON = float(os.environ.get("PANEL_LAT", "40.7128")), float(os.environ.get("PANEL_LON", "-74.0060"))
PLACE = os.environ.get("PANEL_PLACE", "New York")
REFRESH = int(os.environ.get("PANEL_REFRESH", "15"))
DATA = Path(os.environ.get("PANEL_DATA", "/data"))
APP = Path(__file__).parent
IPAD = os.environ.get("PANEL_IPAD_IP", "192.168.1.60")   # the only client allowed to run actions
# devices allowed to change settings (theme, style, mute); defaults to the iPad's /24
LAN_NET = ipaddress.ip_network(os.environ.get("PANEL_LAN_NET") or IPAD + "/24", strict=False)
FONTS = Path(os.environ.get("PANEL_FONTS", str(APP / "fonts")))
# reverse proxy (host name or IP) whose Remote-User header means "logged in"; empty = trust none.
# Only set this if the proxy puts its own login in front of the panel and overwrites that header (Traefik + Authelia do).
PROXY = os.environ.get("PANEL_PROXY", "")
DEMO = os.environ.get("PANEL_DEMO") == "1"
IPAD_STALE = int(os.environ.get("PANEL_IPAD_STALE", "900"))
LAST = {"ipad": 0.0, "build": 0.0}
if DEMO:
    import demo


def load_config():
    if DEMO:
        return {"hosts": [{"id": h["id"], "title": h["title"], "subtitle": h["subtitle"]} for h in demo.HOSTS]}
    for p in (os.environ.get("PANEL_CONFIG"), APP / "panel.json", APP / "panel.example.json"):
        if p and Path(p).is_file():
            return json.loads(Path(p).read_text())
    raise SystemExit("no panel.json (copy panel.example.json)")


CFG = load_config()
# id, title, subtitle, Kuma instance label (the `kuma` label Prometheus adds to that host's Kuma metrics)
HOSTS = [(h["id"], h.get("title", h["id"]), h.get("subtitle", ""), h.get("kuma", "")) for h in CFG["hosts"]]
TS_PEER = {h["id"]: h["tailscale_peer"] for h in CFG["hosts"] if h.get("tailscale_peer")}
MACHINE = {h["id"]: h["machine"] for h in CFG["hosts"] if h.get("machine")}
LOCAL_HOST = CFG.get("local_host", HOSTS[0][0])          # the host the panel runs on (WAN check, "local" link)
VPN_RE = CFG.get("vpn_monitor_regex", "(?i).*(gluetun|vpn).*")
DNS_LABEL = CFG.get("dns_label", "DNS")
CHIME_HOURS = CFG.get("chime_hours", [8, 23])
MOUNTS = CFG.get("mounts_regex", '/|/data|/home|/mnt/.+|/srv/.+')

# ---------------------------------------------------------------- Prometheus

def prom(q):
    url = f"{PROM}/api/v1/query?query={urllib.parse.quote(q)}"
    with urllib.request.urlopen(url, timeout=10) as r:
        return json.load(r)["data"]["result"]


def by_host(q, key="host"):
    return {x["metric"].get(key, ""): float(x["value"][1]) for x in prom(q)}


def scalar(q, default=None):
    r = prom(q)
    return float(r[0]["value"][1]) if r else default


def labels_of(q):
    r = prom(q)
    return r[0]["metric"] if r else {}


def device_batteries():
    """Chips for battery devices that aren't hosts (e.g. the iPad running this panel), from the
    homelab_device_battery_* metrics a poller writes (one series set per device label)."""
    dev = {}
    for x in prom('{__name__=~"homelab_device_battery_.+"}'):
        k = x["metric"].get("device")
        if k:
            d = dev.setdefault(k, {"name": x["metric"].get("name", k)})
            d[x["metric"]["__name__"][len("homelab_device_battery_"):]] = float(x["value"][1])
    falling = {x["metric"]["device"] for x in prom('delta(homelab_device_battery_level_percent[30m]) < -3')}
    worn_fast = {x["metric"]["device"] for x in prom(
        '100 * (homelab_device_battery_max_capacity_mah offset 7d - homelab_device_battery_max_capacity_mah)'
        ' / homelab_device_battery_design_capacity_mah > 2')}
    chips = []
    for k, d in sorted(dev.items()):
        lvl = d.get("level_percent")
        if lvl is None or time.time() - d.get("sample_timestamp_seconds", 0) > 1800:
            chips.append({"id": f"battery-{k}", "label": f"{d['name']} · no battery data", "state": "unknown"})
            continue
        plugged = d.get("external_connected") == 1
        notes = []
        if plugged and 0 < d.get("adapter_current_ma", 0) <= 1000:
            notes.append("weak charger")
        if plugged and k in falling:
            notes.append("draining while plugged in")
        if d.get("temperature_celsius", 0) > 35:
            notes.append(f"hot {d['temperature_celsius'] * 9 / 5 + 32:.0f}°F")
        health = 100 * d.get("max_capacity_mah", 0) / d["design_capacity_mah"] if d.get("design_capacity_mah") else None
        if k in worn_fast:
            notes.append(f"health dropping fast ({health:.0f}%)")
        elif health is not None and health < 80:
            notes.append(f"health {health:.0f}%")
        if not plugged and lvl <= 20:
            notes.append("low")
        crit = lvl <= 10 and (not plugged or k in falling)
        chips.append({"id": f"battery-{k}", "label": " · ".join([f"{d['name']} {lvl:.0f}%"] + notes),
                      "state": "crit" if crit else ("warn" if notes else "ok"),
                      "battery": {"level": round(lvl), "plugged": plugged, "charging": d.get("charging") == 1}})
    return chips


def series(q, hours=24, step=1800):
    end = time.time()
    url = (f"{PROM}/api/v1/query_range?query={urllib.parse.quote(q)}"
           f"&start={end - hours * 3600:.0f}&end={end:.0f}&step={step}")
    with urllib.request.urlopen(url, timeout=15) as r:
        res = json.load(r)["data"]["result"]
    return {x["metric"].get("host", ""): [round(float(v), 1) for _, v in x["values"]] for x in res}

# ---------------------------------------------------------------- weather + sun

_wx = {"t": 0, "v": None}


def weather():
    if time.time() - _wx["t"] < 600 and _wx["v"]:
        return _wx["v"]
    try:
        url = ("https://api.open-meteo.com/v1/forecast?latitude=%s&longitude=%s"
               "&current=temperature_2m,weather_code,is_day&daily=temperature_2m_max,temperature_2m_min"
               "&temperature_unit=fahrenheit&timezone=auto&forecast_days=1") % (LAT, LON)
        with urllib.request.urlopen(url, timeout=10) as r:
            d = json.load(r)
        c = d["current"]
        _wx["v"] = {"temp_f": round(c["temperature_2m"]), "code": c["weather_code"], "is_day": c["is_day"],
                    "text": WMO.get(c["weather_code"], ""), "hi": round(d["daily"]["temperature_2m_max"][0]),
                    "lo": round(d["daily"]["temperature_2m_min"][0]), "place": PLACE}
        _wx["t"] = time.time()
    except Exception:
        pass
    return _wx["v"]


WMO = {0: "Clear", 1: "Mostly clear", 2: "Partly cloudy", 3: "Cloudy", 45: "Fog", 48: "Fog",
       51: "Drizzle", 53: "Drizzle", 55: "Drizzle", 61: "Rain", 63: "Rain", 65: "Heavy rain",
       71: "Snow", 73: "Snow", 75: "Heavy snow", 80: "Showers", 81: "Showers", 82: "Heavy showers",
       95: "Thunderstorm", 96: "Thunderstorm", 99: "Thunderstorm"}


def sun_times(day, lat=LAT, lon=LON):
    """Sunrise/sunset (UTC datetimes) by the NOAA algorithm."""
    n = day.timetuple().tm_yday
    g = 2 * math.pi / 365 * (n - 1)
    eq = 229.18 * (0.000075 + 0.001868 * math.cos(g) - 0.032077 * math.sin(g)
                   - 0.014615 * math.cos(2 * g) - 0.040849 * math.sin(2 * g))
    decl = (0.006918 - 0.399912 * math.cos(g) + 0.070257 * math.sin(g) - 0.006758 * math.cos(2 * g)
            + 0.000907 * math.sin(2 * g) - 0.002697 * math.cos(3 * g) + 0.00148 * math.sin(3 * g))
    ha = math.degrees(math.acos(math.cos(math.radians(90.833)) / (math.cos(math.radians(lat)) * math.cos(decl))
                                - math.tan(math.radians(lat)) * math.tan(decl)))
    base = datetime(day.year, day.month, day.day, tzinfo=timezone.utc)
    rise = base + timedelta(minutes=720 - 4 * (lon + ha) - eq)
    sett = base + timedelta(minutes=720 - 4 * (lon - ha) - eq)
    return rise, sett

# ---------------------------------------------------------------- settings

# Overview styles. "classic" is the original look (its light/dark comes from "theme"); the others are
# full-screen themes drawn by the app and the web page. Keep in step with HLSkin.m and index.html.
STYLES = ("classic", "cluster", "departures", "aurora", "rack", "window", "pixel", "bedside")
DEFAULTS = {"theme": "auto", "style": "classic", "mute": False}


def settings():
    try:
        cur = {**DEFAULTS, **json.loads((DATA / "settings.json").read_text())}
    except Exception:
        cur = dict(DEFAULTS)
    if cur.get("style") not in STYLES:
        cur["style"] = "classic"
    return cur


def save_settings(new):
    cur = settings()
    if new.get("theme") in ("auto", "light", "dark"):
        cur["theme"] = new["theme"]
    if new.get("style") in STYLES:
        cur["style"] = new["style"]
    if isinstance(new.get("mute"), bool):
        cur["mute"] = new["mute"]
    tmp = DATA / ".settings.tmp"
    tmp.write_text(json.dumps(cur))
    tmp.replace(DATA / "settings.json")
    return cur


def is_daylight(now):
    rise, sett = sun_times(now.astimezone(TZ).date())
    return rise <= now <= sett


def theme_now(mode, now):
    if mode in ("light", "dark"):
        return mode
    return "light" if is_daylight(now) else "dark"


def look(st, now):
    """Top-level fields every client styles itself from."""
    return {"style": st["style"], "daylight": is_daylight(now)}

# ---------------------------------------------------------------- alerts -> words

PRIORITY = ["HostUnreachable", "WanDown", "VpnDown", "DnsDown", "TraefikDown", "KeyAppDown", "KumaUnreachable",
            "SmartFailing", "SmartAttributesBad", "FilesystemReadOnly", "BackupStale", "DiskAlmostFull",
            "ContainerUnhealthy", "HighTemperature", "MonitorDown", "TailscaleRelayed", "ExporterDown", "TextfileStale"]


def phrase(a):
    n, l = a["labels"]["alertname"], a["labels"]
    h = l.get("host", "")
    if n == "HostUnreachable":
        return f"{h} is unreachable"
    if n in ("SmartFailing", "SmartAttributesBad"):
        what = l.get("attribute_name", "")
        return f"{h} disk is failing" if what in ("Current_Pending_Sector", "Offline_Uncorrectable", "") \
            else f"{h} disk has reallocated sectors"
    if n == "BackupStale":
        return f"{h} backup is late ({l.get('exported_job', '')})"
    if n == "ContainerUnhealthy":
        return f"{l.get('name', '?')} is unhealthy on {h}"
    if n == "MonitorDown":
        return f"{l.get('monitor_name', '?')} is down"
    if n == "DiskAlmostFull":
        return f"{h} {l.get('mountpoint', '')} is almost full"
    if n == "TailscaleRelayed":
        return f"Tailscale to {l.get('peer', '?')} is relayed"
    return a["annotations"].get("summary", n)


def alerts():
    with urllib.request.urlopen(f"{PROM}/api/v1/alerts", timeout=10) as r:
        raw = [a for a in json.load(r)["data"]["alerts"] if a["state"] == "firing"]
    seen, out = set(), []
    def rank(a):
        n = a["labels"]["alertname"]
        failing = n == "SmartAttributesBad" and a["labels"].get("attribute_name") != "Reallocated_Sector_Ct"
        return (a["labels"].get("severity") != "critical", PRIORITY.index(n) if n in PRIORITY else 99,
                not failing, a.get("activeAt", ""))
    for a in sorted(raw, key=rank):
        p = phrase(a)
        if p in seen:
            continue
        seen.add(p)
        out.append({"severity": a["labels"].get("severity", "warning"), "host": a["labels"].get("host", ""),
                    "name": a["labels"]["alertname"], "text": p, "since": a.get("activeAt", "")[:19] + "Z"})
    return out

# ---------------------------------------------------------------- alert history (started/resolved)

HISTORY_FILE = DATA / "history.jsonl"
_prev_alerts = None


def track_history(al):
    global _prev_alerts
    cur = {(a["name"], a["text"]): a for a in al}
    if _prev_alerts is None:       # first pass after start: don't log everything as new
        _prev_alerts = cur
        return
    ts = datetime.now(timezone.utc).isoformat(timespec="seconds")
    ev = [{"ts": ts, "event": "started", **{k: a[k] for k in ("severity", "host", "text", "since")}}
          for k, a in cur.items() if k not in _prev_alerts]
    ev += [{"ts": ts, "event": "resolved", **{k: a[k] for k in ("severity", "host", "text", "since")}}
           for k, a in _prev_alerts.items() if k not in cur]
    _prev_alerts = cur
    if ev:
        with open(HISTORY_FILE, "a") as f:
            for e in ev:
                f.write(json.dumps(e) + "\n")


def history(n=40):
    try:
        lines = HISTORY_FILE.read_text().splitlines()[-n:]
    except Exception:
        return []
    return [json.loads(l) for l in reversed(lines) if l.strip()]

# ---------------------------------------------------------------- state

def build_state():
    now = datetime.now(timezone.utc)
    st = settings()
    if DEMO:
        rise, sett = sun_times(now.astimezone(TZ).date())
        return {**demo.state(st, {"rise": rise.isoformat(), "set": sett.isoformat()}, theme_now(st["theme"], now),
                             str(TZ), PLACE), **look(st, now)}
    up = by_host('up{job="node"}')
    uptime = by_host('time() - node_boot_time_seconds')
    cpu = by_host('100 * (1 - avg by (host) (rate(node_cpu_seconds_total{mode="idle"}[5m])))')
    ram = by_host('100 * (1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)')
    temp = by_host('max by (host) (node_hwmon_temp_celsius)')
    disk = by_host(f'max by (host) (100 * (1 - node_filesystem_avail_bytes{{mountpoint=~"{MOUNTS}"}} '
                   f'/ node_filesystem_size_bytes{{mountpoint=~"{MOUNTS}"}}))')
    run = by_host('sum by (host) (homelab_container_running)')
    tot = by_host('count by (host) (homelab_container_running)')
    unh = by_host('count by (host) (homelab_container_health == 0)')
    direct = by_host('homelab_tailscale_peer_direct', key="peer")
    bat = by_host('max by (host) (node_power_supply_capacity)')
    ac = by_host('max by (host) (node_power_supply_online)')
    chg = by_host('max by (host) (node_power_supply_info{status="Charging"})')
    spark = series('100 * (1 - avg by (host) (rate(node_cpu_seconds_total{mode="idle"}[30m])))')
    al = alerts()
    track_history(al)

    hosts = []
    for hid, title, sub, _k in HOSTS:
        mine = [a for a in al if a["host"] == hid]
        crit = sum(a["severity"] == "critical" for a in mine)
        warn = len(mine) - crit
        reachable = up.get(hid, 0) == 1
        state = "crit" if crit or not reachable else ("warn" if warn else "ok")
        hosts.append({
            "id": hid, "title": title, "subtitle": sub, "state": state, "reachable": reachable,
            "critical": crit, "warnings": warn, "uptime_s": int(uptime.get(hid, 0)),
            "cpu": round(cpu.get(hid, 0), 1), "ram": round(ram.get(hid, 0), 1),
            "temp_c": round(temp[hid], 1) if hid in temp else None,
            "disk": round(disk.get(hid, 0), 1),
            "apps_running": int(run.get(hid, 0)), "apps_total": int(tot.get(hid, 0)),
            "apps_unhealthy": int(unh.get(hid, 0)),
            "tailscale": "local" if hid not in TS_PEER else ("direct" if direct.get(TS_PEER[hid]) == 1 else "relayed"),
            "cpu_24h": spark.get(hid, []),
            "battery": {"level": round(bat[hid]), "plugged": ac.get(hid) == 1, "charging": chg.get(hid) == 1}
                       if hid in bat else None,
            "top_alert": mine[0]["text"] if mine else None,
        })

    crit_all = [a for a in al if a["severity"] == "critical"]
    if not al:
        title, level = "Everything is running smoothly", "ok"
    else:
        t = al[0]["text"]
        starts_host = any(t.startswith(h[0]) for h in HOSTS)
        title, level = (t if starts_host else t[0].upper() + t[1:]), al[0]["severity"]
    more = [a["text"] for a in al[1:3]]
    mon_up = scalar('count(monitor_status{monitor_type!="group"} == 1)', 0)
    mon_tot = scalar('count(monitor_status{monitor_type!="group"})', 0)

    wan = scalar(f'min(homelab_wan_ping_ok{{host="{LOCAL_HOST}"}})')
    on_backup = scalar(f'max(homelab_wan_failover_active{{host="{LOCAL_HOST}"}})') == 1
    backup_isp = labels_of(f'homelab_wan_link_up{{host="{LOCAL_HOST}",link="backup"}}').get("isp", "") if on_backup else ""
    vpn = scalar(f'min(monitor_status{{monitor_name=~"{VPN_RE}"}})')
    dns_down = scalar('count(monitor_status{monitor_name=~"(?i).*pi-?hole.*dns.*", monitor_name!~"(?i).*sync.*"} == 0)', 0)
    relayed = [p for p in TS_PEER.values() if direct.get(p) != 1]
    oldest_backup = scalar('max(time() - homelab_backup_last_success_timestamp_seconds)')
    chips = [
        {"id": "internet", "label": f"Internet · {backup_isp} backup".replace("  ", " ") if on_backup else "Internet",
         "state": "crit" if wan == 0 else ("warn" if on_backup else ("ok" if wan == 1 else "unknown"))},
        {"id": "vpn", "label": "VPN", "state": "ok" if vpn == 1 else ("crit" if vpn == 0 else "unknown")},
        {"id": "dns", "label": DNS_LABEL, "state": "ok" if not dns_down else "crit"},
        {"id": "tailscale", "label": "Tailscale · all direct" if not relayed else f"Tailscale · {', '.join(relayed)} relayed",
         "state": "ok" if not relayed else "warn"},
        {"id": "backups", "label": "Backups · all < 24 h" if (oldest_backup or 0) < 26 * 3600
         else f"Backups · oldest {int((oldest_backup or 0) // 3600)} h", "state": "ok" if (oldest_backup or 0) < 26 * 3600 else "warn"},
    ] + device_batteries()
    rise, sett = sun_times(now.astimezone(TZ).date())
    body = {
        "summary": {"level": level, "title": title, "more": more, "extra": max(0, len(al) - 3),
                    "line": f"{sum(h['reachable'] for h in hosts)} of {len(hosts)} hosts online · {int(mon_up)}/{int(mon_tot)} monitors up"},
        "critical": bool(crit_all), "hosts": hosts, "chips": chips, "alerts": al,
        "settings": st, "weather": weather(),
        "sun": {"rise": rise.isoformat(), "set": sett.isoformat()},
        "chime_hours": CHIME_HOURS,
    }
    v = hashlib.sha1(json.dumps(body, sort_keys=True, default=str).encode()).hexdigest()[:12]
    body.update({"v": v, "generated_at": now.isoformat(), "theme": theme_now(st["theme"], now),
                 "tz": str(TZ), **look(st, now)})
    return body


def _labels(q):
    r = prom(q)
    return r[0]["metric"] if r else {}


def hardware(hid):
    sel = f'host="{hid}"'
    dmi, os_, hw = _labels(f'node_dmi_info{{{sel}}}'), _labels(f'node_os_info{{{sel}}}'), _labels(f'homelab_hw_info{{{sel}}}')
    cores = int(scalar(f'count(node_cpu_seconds_total{{{sel},mode="idle"}})', 0))
    mem = scalar(f'node_memory_MemTotal_bytes{{{sel}}}', 0)
    virt = hw.get("virt") or ("kvm" if dmi.get("system_vendor") == "QEMU" or dmi.get("chassis_vendor") == "QEMU" else "none")
    if virt not in ("none", "", "unknown"):
        bios = dmi.get("bios_vendor", "")
        machine = "Proxmox VM" if "Proxmox" in bios else "Oracle Cloud VM" if bios == "Oracle" else f"{virt} VM"
    else:
        fam, prod, vend = dmi.get("product_family", ""), dmi.get("product_name", ""), dmi.get("system_vendor", "")
        machine = fam if fam and not fam.startswith("103C_") else f"{vend} {prod}".strip()
        if fam.startswith("103C_"):           # HP family strings look like "103C_5335KV HP Envy"
            machine = f"{prod} ({dmi.get('product_sku', '')})".strip()
        if vend.upper() == "LENOVO" and fam:
            machine = f"Lenovo {fam} ({prod})"
    ifaces = prom(f'node_network_speed_bytes{{{sel},device!~"lo|docker.*|br-.*|veth.*|tailscale.*"}} > 0')
    nic = max((float(x["value"][1]) * 8 / 1e6 for x in ifaces), default=0)
    drives = []
    cap = {x["metric"]["device"]: float(x["value"][1]) for x in prom(f'smartctl_device_capacity_bytes{{{sel}}}')}
    for x in prom(f'smartctl_device{{{sel}}}'):
        m = x["metric"]
        drives.append({"model": m.get("model_name", "?"), "size_gb": round(cap.get(m["device"], 0) / 1e9),
                       "kind": "NVMe" if m.get("protocol") == "NVMe" else ("USB" if m["device"].startswith("usb-") else "SATA"),
                       "form": m.get("form_factor", "")})
    if not drives:   # VMs: show the virtual disks' total
        tot = scalar(f'sum(node_filesystem_size_bytes{{{sel},mountpoint=~"{MOUNTS}"}})', 0)
        drives.append({"model": "virtual disk", "size_gb": round(tot / 1e9), "kind": "virtual", "form": ""})
    machine = MACHINE.get(hid, machine)
    rows = [
        ["Machine", machine],
        ["CPU", f"{hw.get('cpu') or '?'} · {cores} {'vCPU' if virt not in ('none', '') else 'threads'}"],
        ["Memory", f"{mem / 2**30:.0f} GB"],
    ]
    for d in sorted(drives, key=lambda d: (d["kind"] == "USB", -d["size_gb"])):
        rows.append(["Drive", f"{d['model']} · {d['size_gb']} GB {d['kind']}".replace("  ", " ")])
    if nic:
        rows.append(["Network", f"{nic / 1000:g} Gb/s" if nic >= 1000 else f"{nic:g} Mb/s"])
    if dmi.get("bios_version") and virt in ("none", ""):
        rows.append(["Firmware", f"{dmi.get('bios_vendor', '')} {dmi['bios_version']}".strip()])
    rows.append(["OS", os_.get("pretty_name", "?")])
    return rows


def host_detail(hid):
    if DEMO:
        return demo.host(hid)
    if hid not in {h[0] for h in HOSTS}:
        return None
    kuma = {h[0]: h[3] for h in HOSTS}[hid]
    sel = f'host="{hid}"'
    fs = prom(f'node_filesystem_size_bytes{{{sel},mountpoint=~"{MOUNTS}"}}')
    avail = {x["metric"]["mountpoint"]: float(x["value"][1]) for x in prom(f'node_filesystem_avail_bytes{{{sel},mountpoint=~"{MOUNTS}"}}')}
    ro = {x["metric"]["mountpoint"]: float(x["value"][1]) for x in prom(f'node_filesystem_readonly{{{sel},mountpoint=~"{MOUNTS}"}}')}
    disks = []
    for x in fs:
        mp, size = x["metric"]["mountpoint"], float(x["value"][1])
        if size <= 0:
            continue
        disks.append({"mount": mp, "size_gb": round(size / 1e9), "used_pct": round(100 * (1 - avail.get(mp, 0) / size), 1),
                      "readonly": ro.get(mp) == 1})
    smart = []
    status = {x["metric"]["device"]: float(x["value"][1]) for x in prom(f'smartctl_device_smart_status{{{sel}}}')}
    temps = {x["metric"]["device"]: float(x["value"][1]) for x in prom(f'smartctl_device_temperature{{{sel},temperature_type="current"}}')}
    bad = {}
    for x in prom(f'smartctl_device_attribute{{{sel},attribute_value_type="raw",attribute_name=~"Reallocated_Sector_Ct|Current_Pending_Sector|Offline_Uncorrectable"}} > 0'):
        bad.setdefault(x["metric"]["device"], {})[x["metric"]["attribute_name"]] = int(float(x["value"][1]))
    for dev, ok in sorted(status.items()):
        smart.append({"device": dev, "passed": ok == 1, "temp_c": temps.get(dev), "bad": bad.get(dev, {})})
    cpu = {x["metric"]["name"]: float(x["value"][1]) for x in prom(f'homelab_container_cpu_percent{{{sel}}}')}
    mem = {x["metric"]["name"]: float(x["value"][1]) for x in prom(f'homelab_container_memory_bytes{{{sel}}}')}
    health = {x["metric"]["name"]: float(x["value"][1]) for x in prom(f'homelab_container_health{{{sel}}}')}
    running = {x["metric"]["name"]: float(x["value"][1]) for x in prom(f'homelab_container_running{{{sel}}}')}
    hname = {1: "healthy", 0: "unhealthy", 0.5: "starting", -1: "none"}
    containers = sorted(({"name": n, "running": running.get(n) == 1, "cpu": round(cpu.get(n, 0), 1),
                          "mem_mb": round(mem.get(n, 0) / 1e6), "health": hname.get(health.get(n, -1), "none")}
                         for n in running), key=lambda c: (c["health"] != "unhealthy", c["running"], -c["cpu"]))
    mons = prom(f'monitor_status{{kuma="{kuma}",monitor_type!="group"}}')
    monitors = {"up": sum(float(m["value"][1]) == 1 for m in mons), "total": len(mons),
                "down": sorted(m["metric"]["monitor_name"] for m in mons if float(m["value"][1]) == 0)}
    backups = [{"job": x["metric"].get("exported_job", "?"), "age_h": round((time.time() - float(x["value"][1])) / 3600, 1)}
               for x in prom(f'homelab_backup_last_success_timestamp_seconds{{{sel}}}')]
    uname = prom(f'node_uname_info{{{sel}}}')
    battery = None
    cap = scalar(f'max(node_power_supply_capacity{{{sel}}})')
    if cap is not None:
        info = labels_of(f'node_power_supply_info{{{sel},type="Battery"}}')
        full = scalar(f'max(node_power_supply_charge_full{{{sel}}})') or scalar(f'max(node_power_supply_energy_full{{{sel}}})')
        design = (scalar(f'max(node_power_supply_charge_full_design{{{sel}}})')
                  or scalar(f'max(node_power_supply_energy_full_design{{{sel}}})'))
        battery = {"level": round(cap), "status": info.get("status", ""),
                   "plugged": scalar(f'max(node_power_supply_online{{{sel}}})') == 1,
                   "health": round(100 * full / design) if full and design else None,
                   "cycles": int(scalar(f'max(node_power_supply_cyclecount{{{sel}}})', 0)) or None}
    return {"hardware": hardware(hid),
        "id": hid, "disks": sorted(disks, key=lambda d: d["mount"]), "smart": smart, "containers": containers,
        "monitors": monitors, "backups": backups, "battery": battery,
        "apt_upgradable": int(scalar(f'homelab_apt_upgradable{{{sel}}}', -1)),
        "reboot_required": scalar(f'homelab_reboot_required{{{sel}}}', 0) == 1,
        "kernel": uname[0]["metric"].get("release") if uname else None,
        "alerts": [a for a in STATE.get("alerts", []) if a["host"] == hid],
    }

# ---------------------------------------------------------------- loop + HTTP

STATE, COND, KICK = {}, threading.Condition(), threading.Event()


def loop():
    global STATE
    while True:
        try:
            s = build_state()
            LAST["build"] = time.time()
            with COND:
                STATE = s
                COND.notify_all()   # events waiters re-check v themselves; refresh waiters need every rebuild
        except Exception as e:  # keep serving the last good state
            print("refresh failed:", repr(e), flush=True)
        KICK.wait(REFRESH)
        KICK.clear()


QUEUE, RESULTS = DATA / "queue", DATA / "results"


def runner_status():
    try:
        st = json.loads((DATA / "runner-status.json").read_text())
    except Exception:
        return {"alive": False, "hosts": {}, "jobs": {}}
    age = time.time() - datetime.fromisoformat(st["checked"]).timestamp()
    st["alive"] = age < 600
    return st


def actions_view():
    if DEMO:
        return demo.actions()
    st = runner_status()
    restarts = []
    for hid, *_ in HOSTS:
        h = st.get("hosts", {}).get(hid, {})
        for n in h.get("unhealthy", []):
            restarts.append({"host": hid, "name": n})
    try:
        log = [json.loads(l) for l in (DATA / "actions.log").read_text().splitlines()[-15:] if l.strip()]
    except Exception:
        log = []
    return {"runner": st.get("alive", False), "checked": st.get("checked"),
            "piholes": st.get("piholes", 0), "pause_min": st.get("pause_min", 5),
            "restart_hosts": {h: v.get("ok", False) for h, v in st.get("hosts", {}).items()},
            "jobs": [{"id": k, "label": v} for k, v in st.get("jobs", {}).items()],
            "restarts": restarts, "recent": list(reversed(log))}


def enqueue(body, client):
    a = body.get("action")
    req = {"action": a, "from": client, "ts": time.time()}
    if a == "run":
        req["job"] = str(body.get("job", ""))
    elif a == "restart":
        req["host"], req["name"] = str(body.get("host", "")), str(body.get("name", ""))
    elif a not in ("pihole-pause", "pihole-resume"):
        return None
    req["id"] = secrets.token_hex(8)
    if DEMO:
        return demo.enqueue(body, req["id"])
    QUEUE.mkdir(parents=True, exist_ok=True)
    tmp = QUEUE / f".{req['id']}.tmp"
    tmp.write_text(json.dumps(req))
    tmp.replace(QUEUE / f"{req['id']}.json")
    return req["id"]


class H(BaseHTTPRequestHandler):
    server_version = "homelab-panel/1"

    def log_message(self, *a):
        pass

    def send(self, code, body, ctype="application/json; charset=utf-8"):
        data = body if isinstance(body, bytes) else json.dumps(body, separators=(",", ":")).encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def from_ipad(self):
        # direct LAN connection from the iPad only; anything via Traefik has X-Forwarded-For
        if DEMO:
            return True
        return self.client_address[0] == IPAD and "X-Forwarded-For" not in self.headers

    def from_lan(self):
        # direct connection from a device on the home network; Traefik and Tailscale don't count
        if DEMO:
            return True
        try:
            ip = ipaddress.ip_address(self.client_address[0])
        except ValueError:
            return False
        return ip in LAN_NET and "X-Forwarded-For" not in self.headers

    def logged_in(self):
        # through the login proxy; the peer address is checked because anyone can type a Remote-User header
        if not PROXY or not self.headers.get("Remote-User"):
            return False
        try:
            return self.client_address[0] in socket.gethostbyname_ex(PROXY)[2]   # looked up each time: container IPs move
        except OSError:
            return False

    def handle_one_request(self):
        if self.client_address[0] == IPAD:
            LAST["ipad"] = time.time()
        return super().handle_one_request()

    def do_POST(self):
        u = urllib.parse.urlparse(self.path)
        try:
            if self.headers.get("X-Panel") != "1":
                return self.send(403, {"error": "missing X-Panel header"})
            if u.path == "/api/settings" and not (self.from_lan() or self.logged_in()):
                return self.send(403, {"error": "settings can only be changed from the home network or when logged in"})
            if u.path != "/api/settings" and not self.from_ipad():
                return self.send(403, {"error": "actions are only accepted from the panel iPad"})
            n = min(int(self.headers.get("Content-Length") or 0), 4096)
            body = json.loads(self.rfile.read(n) or b"{}")
            if u.path == "/api/settings":
                cur = save_settings(body)
                KICK.set()
                return self.send(200, cur)
            if u.path == "/api/action":
                rid = enqueue(body, self.client_address[0])
                return self.send(202, {"id": rid}) if rid else self.send(400, {"error": "unknown action"})
            return self.send(404, {"error": "not found"})
        except (ValueError, json.JSONDecodeError):
            self.send(400, {"error": "bad request"})

    def do_GET(self):
        u = urllib.parse.urlparse(self.path)
        qs = urllib.parse.parse_qs(u.query)
        try:
            if u.path == "/healthz":
                age = time.time() - LAST["build"]
                ok = bool(STATE) and age < 120
                return self.send(200 if ok else 503, {"ok": ok, "v": STATE.get("v"), "built_s_ago": round(age)})
            if u.path == "/api/ipad":
                age = time.time() - LAST["ipad"] if LAST["ipad"] else None
                ok = DEMO or (age is not None and age < IPAD_STALE)
                return self.send(200 if ok else 503, {"ok": ok, "last_seen_s_ago": None if age is None else round(age)})
            if u.path == "/api/runner/health":
                ok = DEMO or runner_status().get("alive", False)
                return self.send(200 if ok else 503, {"ok": ok})
            if DEMO and u.path == "/api/demo":
                sc = qs.get("scenario", [""])[0]
                if sc in ("normal", "critical"):
                    demo.SCENARIO["name"] = sc
                    KICK.set()
                return self.send(200, demo.SCENARIO)
            if u.path == "/api/state":
                return self.send(200, STATE) if STATE else self.send(503, {"error": "warming up"})
            if u.path == "/api/events":
                v = qs.get("v", [""])[0]
                with COND:
                    COND.wait_for(lambda: STATE.get("v") != v, timeout=25)
                return self.send(200, {"v": STATE.get("v"), "critical": STATE.get("critical")})
            if u.path == "/api/refresh":   # pull-to-refresh: rebuild now, wait up to 10 s for it
                t0 = STATE.get("generated_at")
                KICK.set()
                with COND:
                    COND.wait_for(lambda: STATE.get("generated_at") != t0, timeout=10)
                return self.send(200, STATE)
            if u.path == "/api/whoami":
                return self.send(200, {"ip": self.client_address[0], "panel_ipad": self.from_ipad()})
            if u.path == "/api/actions":
                return self.send(200, {**actions_view(), "can_act": self.from_ipad()})
            if u.path == "/api/history":
                if DEMO:
                    return self.send(200, demo.history())
                return self.send(200, {"active": STATE.get("alerts", []), "history": history()})
            m = re.fullmatch(r"/api/action/([a-f0-9]{16})", u.path)
            if m and DEMO:
                return self.send(200, demo.result(m.group(1)))
            if m:
                f = RESULTS / f"{m.group(1)}.json"
                return self.send(200, json.loads(f.read_text())) if f.is_file() else self.send(200, {"status": "queued"})
            m = re.fullmatch(r"/fonts/(Panel-(?:Light|Regular|Medium|Semibold|Bold)\.ttf)", u.path)
            if m and (FONTS / m.group(1)).is_file():
                data = (FONTS / m.group(1)).read_bytes()
                self.send_response(200)
                self.send_header("Content-Type", "font/ttf")
                self.send_header("Cache-Control", "public, max-age=2592000")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                return self.wfile.write(data)
            m = re.fullmatch(r"/api/host/([\w-]+)", u.path)
            if m:
                d = host_detail(m.group(1))
                return self.send(200, d) if d else self.send(404, {"error": "unknown host"})
            if u.path in ("/", "/index.html"):
                return self.send(200, (APP / "index.html").read_bytes(), "text/html; charset=utf-8")
            if u.path == "/themes.js":   # the web page's overview themes
                return self.send(200, (APP / "themes.js").read_bytes(), "application/javascript; charset=utf-8")
            return self.send(404, {"error": "not found"})
        except BrokenPipeError:
            pass
        except Exception as e:
            self.send(500, {"error": repr(e)})


if __name__ == "__main__":
    DATA.mkdir(parents=True, exist_ok=True)
    threading.Thread(target=loop, daemon=True).start()
    ThreadingHTTPServer.daemon_threads = True
    ThreadingHTTPServer(("0.0.0.0", int(os.environ.get("PANEL_PORT", "8099"))), H).serve_forever()
