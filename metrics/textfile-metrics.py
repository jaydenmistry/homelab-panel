#!/usr/bin/env python3
"""Write homelab metrics for node_exporter's textfile collector.

Run from cron every minute (as the docker user). Writes
$TEXTFILE_DIR/homelab.prom atomically. The same script runs on every host; backup
checks come from backups.json next to the script (see backups.example.json),
selected by hostname. Metrics:

  homelab_reboot_required                       1 if /var/run/reboot-required exists
  homelab_apt_upgradable                        pending apt upgrades (refreshed every 15 min)
  homelab_container_running{name}               1 running, 0 not
  homelab_container_health{name}                1 healthy, 0 unhealthy, 0.5 starting, -1 no healthcheck
  homelab_container_cpu_percent{name}           docker stats CPU % (100 = one core)
  homelab_container_memory_bytes{name}          docker stats memory usage
  homelab_backup_last_success_timestamp_seconds{job}
  homelab_tailscale_peer_online{peer}           (with --tailscale)
  homelab_tailscale_peer_direct{peer}           1 direct, 0 relayed via DERP
  homelab_tailscale_peer_last_seen_seconds{peer}
  homelab_wan_ping_ok{target}                   (with --wan) 1 if a public IP answers ping
  homelab_hw_info{cpu,virt}                    always 1; CPU model and virtualization type
  homelab_textfile_last_run_timestamp_seconds
"""
import json, os, re, socket, subprocess, sys, time
from datetime import datetime
from pathlib import Path

HERE = Path(__file__).resolve().parent
TEXTFILE_DIR = Path(os.environ.get("TEXTFILE_DIR", Path.home() / "homelab-panel/metrics/textfile"))
OUT = TEXTFILE_DIR / "homelab.prom"
APT_CACHE = TEXTFILE_DIR / ".apt-upgradable.cache"
# Tailscale peers to report on (by hostname / MagicDNS name), comma-separated
TS_PEERS = [p for p in os.environ.get("TS_PEERS", "home-server,nas,vm-1,cloud-1").split(",") if p]
# Public IPs for --wan, comma-separated. With a dual-WAN router, avoid any address it pins to one ISP
# (its WAN DNS servers and online-detection targets), or a working failover looks like an outage.
WAN_TARGETS = [t.strip() for t in os.environ.get("WAN_TARGETS", "1.1.1.1,8.8.8.8").split(",") if t.strip()]
STAMP = re.compile(r"^\[(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\] (.*)$")

# job -> (log file, function(lines) -> last success datetime or None)
def last_marker(marker, bad=None):
    """Last '[ts] marker' line; if bad is set, skip runs containing it (a run ends at marker)."""
    def f(lines):
        best, run_bad = None, False
        for line in lines:
            m = STAMP.match(line)
            text = m.group(2) if m else line
            if bad and bad in text:
                run_bad = True
            if m and text.strip() == marker:
                if not run_bad:
                    best = datetime.strptime(m.group(1), "%Y-%m-%d %H:%M:%S")
                run_bad = False
        return best
    return f

def last_line_with(substr):
    def f(lines):
        best = None
        for line in lines:
            m = STAMP.match(line)
            if m and substr in m.group(2):
                best = datetime.strptime(m.group(1), "%Y-%m-%d %H:%M:%S")
        return best
    return f

def last_iso_ok(lines):
    """'2026-12-14T22:30:51-05:00 ok <snapshot>' lines."""
    best = None
    for line in lines:
        parts = line.split()
        if len(parts) >= 2 and parts[1] == "ok":
            try:
                best = datetime.fromisoformat(parts[0])
            except ValueError:
                pass
    return best

def last_iso_up(lines):
    """'2026-12-15T03:30:45+00:00 up ok in 44s; ...' lines."""
    best = None
    for line in lines:
        parts = line.split()
        if len(parts) >= 3 and parts[1] == "up" and parts[2] == "ok":
            try:
                best = datetime.fromisoformat(parts[0])
            except ValueError:
                pass
    return best

PARSERS = {   # backups.json "parser" -> function(lines) -> datetime of the last success
    "marker": lambda arg, bad=None: last_marker(arg, bad=bad),
    "line_with": lambda arg, bad=None: last_line_with(arg),
    "iso_ok": lambda arg, bad=None: last_iso_ok,
    "iso_up": lambda arg, bad=None: last_iso_up,
}


def load_backups(host):
    """backups.json: {"<hostname>": {"<job>": {"log": "~/logs/backup.log", "parser": "marker", "arg": "done"}}}"""
    f = Path(os.environ.get("BACKUPS_CONFIG", HERE / "backups.json"))
    if not f.is_file():
        return {}
    out = {}
    for job, c in json.loads(f.read_text()).get(host, {}).items():
        out[job] = (Path(os.path.expanduser(c["log"])), PARSERS[c["parser"]](c.get("arg"), c.get("bad")))
    return out


def esc(v):
    return str(v).replace("\\", "\\\\").replace('"', '\\"')


def run(cmd, timeout=20):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)


def tail_lines(path, n=4000):
    try:
        with open(path, "rb") as fh:
            fh.seek(0, 2)
            size = fh.tell()
            fh.seek(max(0, size - 512 * 1024))
            return fh.read().decode("utf-8", "replace").splitlines()[-n:]
    except OSError:
        return []


def apt_upgradable():
    try:
        if time.time() - APT_CACHE.stat().st_mtime < 900:
            return int(APT_CACHE.read_text().strip())
    except (OSError, ValueError):
        pass
    try:
        r = run(["apt-get", "-s", "-o", "Debug::NoLocking=1", "dist-upgrade"], timeout=120)
        n = sum(1 for l in r.stdout.splitlines() if l.startswith("Inst "))
    except Exception:
        return None
    APT_CACHE.parent.mkdir(parents=True, exist_ok=True)
    APT_CACHE.write_text(str(n))
    return n


def containers():
    out = []
    try:
        r = run(["docker", "ps", "-a", "--format", "{{.Names}}|{{.State}}|{{.Status}}"])
    except Exception:
        return out
    for line in r.stdout.splitlines():
        name, state, status = (line.split("|", 2) + ["", ""])[:3]
        if "(healthy)" in status:
            h = 1
        elif "(unhealthy)" in status:
            h = 0
        elif "(health: starting)" in status:
            h = 0.5
        else:
            h = -1
        out.append((name, 1 if state == "running" else 0, h))
    return out


UNITS = {"B": 1, "kB": 1e3, "KB": 1e3, "MB": 1e6, "GB": 1e9, "TB": 1e12,
         "KiB": 1024, "MiB": 1024**2, "GiB": 1024**3, "TiB": 1024**4}


def to_bytes(v):
    m = re.match(r"^\s*([\d.]+)\s*([A-Za-z]+)", v)
    return float(m.group(1)) * UNITS.get(m.group(2), 1) if m else 0.0


def container_stats():
    """Per-container CPU/RAM via docker stats (replaces cAdvisor: no socket mount needed)."""
    try:
        r = run(["docker", "stats", "--no-stream", "--format", "{{.Name}}|{{.CPUPerc}}|{{.MemUsage}}"], timeout=40)
    except Exception:
        return []
    out = []
    for line in r.stdout.splitlines():
        try:
            name, cpu, mem = line.split("|", 2)
            out.append((name, float(cpu.strip().rstrip("%") or 0), to_bytes(mem.split("/")[0])))
        except ValueError:
            continue
    return out


def tailscale():
    try:
        st = json.loads(run(["tailscale", "status", "--json"]).stdout)
    except Exception:
        return []
    now = time.time()
    rows = []
    for p in (st.get("Peer") or {}).values():
        host = (p.get("HostName") or "").lower()
        dns = (p.get("DNSName") or "").split(".")[0].lower()
        name = next((n for n in TS_PEERS if n in (host, dns)), None)
        if not name:
            continue
        seen = 0
        ls = p.get("LastSeen") or ""
        if ls and not ls.startswith("0001"):
            try:
                seen = datetime.fromisoformat(ls.replace("Z", "+00:00")).timestamp()
            except ValueError:
                pass
        online = bool(p.get("Online"))
        rows.append((name, 1 if online else 0, 1 if p.get("CurAddr") else 0,
                     now if online else seen))
    return rows


def hw_info():
    """CPU model + virtualization (the rest of the hardware comes from node_exporter's dmi/os/smartctl)."""
    cpu = ""
    try:
        txt = Path("/proc/cpuinfo").read_text()
        m = re.search(r"^model name\s*:\s*(.+)$", txt, re.M)
        cpu = m.group(1).strip() if m else ""
        if not cpu:  # arm64 has no "model name"; lscpu knows the core name
            out = run(["lscpu"], timeout=10).stdout
            m = re.search(r"^Model name:\s*(.+)$", out, re.M)
            v = re.search(r"^Vendor ID:\s*(.+)$", out, re.M)
            cpu = " ".join(x.group(1).strip() for x in (v, m) if x)
    except Exception:
        pass
    cpu = re.sub(r"\((R|TM)\)|\s*@\s*[\d.]+\s*GHz.*$| with Radeon.*$|\bCPU\b", "", cpu, flags=re.I)
    cpu = re.sub(r"\s+", " ", cpu).strip()
    try:
        virt = run(["systemd-detect-virt"], timeout=5).stdout.strip() or "none"
    except Exception:
        virt = "unknown"
    return {"cpu": cpu, "virt": virt}


def main():
    host = socket.gethostname()
    lines = []
    def gauge(name, help_, samples):
        lines.append(f"# HELP {name} {help_}")
        lines.append(f"# TYPE {name} gauge")
        for labels, v in samples:
            lab = ",".join(f'{k}="{esc(val)}"' for k, val in labels.items())
            lines.append(f"{name}{{{lab}}} {v}" if lab else f"{name} {v}")

    gauge("homelab_hw_info", "hardware facts as labels (value always 1)", [(hw_info(), 1)])
    gauge("homelab_reboot_required", "1 if a reboot is pending",
          [({}, 1 if Path("/var/run/reboot-required").exists() else 0)])
    n = apt_upgradable()
    if n is not None:
        gauge("homelab_apt_upgradable", "Pending apt upgrades", [({}, n)])

    cs = containers()
    gauge("homelab_container_running", "1 if the container is running",
          [({"name": c}, r) for c, r, _ in cs])
    gauge("homelab_container_health", "1 healthy, 0 unhealthy, 0.5 starting, -1 no healthcheck",
          [({"name": c}, h) for c, _, h in cs])
    st = container_stats()
    gauge("homelab_container_cpu_percent", "CPU % from docker stats (100 = one core)",
          [({"name": c}, round(cpu, 2)) for c, cpu, _ in st])
    gauge("homelab_container_memory_bytes", "Memory usage from docker stats",
          [({"name": c}, int(m)) for c, _, m in st])

    samples = []
    for job, (path, fn) in load_backups(host).items():
        ts = fn(tail_lines(path))
        samples.append(({"job": job}, int(ts.timestamp()) if ts else 0))
    if samples:
        gauge("homelab_backup_last_success_timestamp_seconds",
              "Last successful run of a backup job (0 = never seen)", samples)

    if "--tailscale" in sys.argv:
        ts = tailscale()
        gauge("homelab_tailscale_peer_online", "Tailscale peer online", [({"peer": p}, o) for p, o, _, _ in ts])
        gauge("homelab_tailscale_peer_direct", "1 direct, 0 relayed", [({"peer": p}, d) for p, _, d, _ in ts])
        gauge("homelab_tailscale_peer_last_seen_seconds", "Last seen (now if online)",
              [({"peer": p}, int(s)) for p, _, _, s in ts])

    if "--wan" in sys.argv:
        res = []
        for t in WAN_TARGETS:
            try:
                ok = run(["ping", "-n", "-c", "2", "-W", "2", t], timeout=10).returncode == 0
            except Exception:
                ok = False
            res.append(({"target": t}, 1 if ok else 0))
        gauge("homelab_wan_ping_ok", "1 if a public IP answers ping from this host", res)

    gauge("homelab_textfile_last_run_timestamp_seconds", "When this script last ran", [({}, int(time.time()))])

    OUT.parent.mkdir(parents=True, exist_ok=True)
    tmp = OUT.with_suffix(".prom.tmp")
    tmp.write_text("\n".join(lines) + "\n")
    tmp.replace(OUT)


if __name__ == "__main__":
    main()
