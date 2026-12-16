#!/usr/bin/env python3
"""Host-side action runner for the iPad status panel (stacks/panel).

The panel container has no Docker socket and no SSH keys. It drops a request
file into <data>/queue/; this runner (on the Docker host, as your user) picks it up,
checks it against the FIXED list below, runs it, and writes the result to
<data>/results/<id>.json, a line to actions.log, and (optionally) a Discord message.
Everything it can do is listed in runner.json (see runner.example.json).

Nothing outside ACTIONS can run; restart only touches containers Docker marks
unhealthy at that moment (re-checked on the target host by bin/panel-remote.sh).

Started by cron every minute under flock (a no-op while one is already running):
  * * * * * flock -n /tmp/panel-runner.lock /path/to/runner/panel-runner.py >> ~/panel-runner.log 2>&1
"""
import json, os, re, subprocess, sys, threading, time, urllib.request
from datetime import datetime, timezone
from pathlib import Path

HERE = Path(__file__).resolve().parent
CFG = json.loads(Path(os.environ.get("RUNNER_CONFIG", HERE / "runner.json")).read_text())
P = Path(os.path.expanduser(CFG.get("data_dir", str(HERE.parent / "server" / "data"))))
QUEUE, RESULTS, LOG = P / "queue", P / "results", P / "actions.log"
STATUS = P / "runner-status.json"
WEBHOOK = Path(os.path.expanduser(CFG.get("discord_webhook_file", "~/.config/homelab-panel/discord-webhook")))

# How to reach panel-remote.sh on each host: null = run it locally, otherwise the ssh command
# (use -F /dev/null + a dedicated key restricted to panel-remote.sh, see README).
REMOTE = {h: (None if cmd is None else [os.path.expanduser(c) for c in cmd]) for h, cmd in CFG["remotes"].items()}
LOCAL_REMOTE = HERE / "panel-remote.sh"
# "Run now" buttons: fixed scripts that already run from cron. id -> (label, [argv, ...], timeout s)
JOBS = {k: (v["label"], [[os.path.expanduser(a) for a in c] for c in v["commands"]], v.get("timeout", 300))
        for k, v in CFG.get("jobs", {}).items()}
PIHOLES = CFG.get("piholes", [])      # [{"name", "url", "password_file"}]
PAUSE_SECONDS = CFG.get("pihole_pause_seconds", 300)
RUNNING, LOCK = set(), threading.Lock()


def now():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def tail(text, n=6):
    return "\n".join([l for l in (text or "").strip().splitlines() if l.strip()][-n:])[-900:]


def remote(host, *args, timeout=60):
    if host not in REMOTE:
        raise ValueError("unknown host")
    cmd = [str(LOCAL_REMOTE), *args] if REMOTE[host] is None else [*REMOTE[host], " ".join(args)]
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    return r.returncode, (r.stdout + r.stderr).strip()


def discord(text):
    try:
        url = WEBHOOK.read_text().strip()
        req = urllib.request.Request(url, data=json.dumps({"content": text, "username": "Homelab panel"}).encode(),
                                     headers={"content-type": "application/json", "user-agent": "homelab-panel/1"})
        urllib.request.urlopen(req, timeout=10).read()
    except Exception as e:
        print(now(), "discord failed:", type(e).__name__, flush=True)


def write_result(rid, **kw):
    tmp = RESULTS / f".{rid}.tmp"
    tmp.write_text(json.dumps({"id": rid, **kw}))
    tmp.replace(RESULTS / f"{rid}.json")


# ------------------------------------------------------------------ actions

class Pihole:
    """Minimal Pi-hole v6 API client (app password login)."""
    def __init__(self, url, password):
        self.url, self.password, self.sid = url.rstrip("/") + "/api", password, None

    def call(self, method, path, body=None):
        req = urllib.request.Request(self.url + path, method=method,
                                     data=json.dumps(body).encode() if body is not None else None)
        req.add_header("content-type", "application/json")
        if self.sid:
            req.add_header("X-FTL-SID", self.sid)
        with urllib.request.urlopen(req, timeout=15) as r:
            raw = r.read()
        return json.loads(raw) if raw else {}

    def __enter__(self):
        s = self.call("POST", "/auth", {"password": self.password}).get("session", {})
        if not s.get("valid"):
            raise RuntimeError("login failed")
        self.sid = s["sid"]
        return self

    def __exit__(self, *exc):
        try:
            self.call("DELETE", "/auth")   # free the session (Pi-hole caps concurrent sessions)
        except Exception:
            pass


def pihole_blocking(enable):
    body = {"blocking": True} if enable else {"blocking": False, "timer": PAUSE_SECONDS}
    out, ok = [], True
    for p in PIHOLES:
        try:
            pw = Path(os.path.expanduser(p["password_file"])).read_text().strip()
            with Pihole(p["url"], pw) as c:
                r = c.call("POST", "/dns/blocking", body)
            out.append(f"{p['name']}: {r.get('blocking', '?')}")
        except Exception as e:
            ok = False
            out.append(f"{p['name']}: FAILED {type(e).__name__}")
    return ok, "; ".join(out) or "no Pi-holes configured"


def run_job(key):
    _, cmds, limit = JOBS[key]
    out, ok = [], True
    for c in cmds:
        try:
            r = subprocess.run(c, capture_output=True, text=True, timeout=limit)
            out.append(tail(r.stdout + r.stderr, 3))
            if r.returncode != 0:
                ok = False
        except subprocess.TimeoutExpired:
            ok = False
            out.append(f"{Path(c[0]).name}: timed out after {limit}s")
    return ok, "\n".join(x for x in out if x) or "done"


def restart(host, name):
    rc, out = remote(host, "restart", name, timeout=120)
    return rc == 0, out or f"exit {rc}"


def describe(req):
    a = req.get("action")
    if a == "pihole-pause":
        return f"Pause Pi-hole blocking for {PAUSE_SECONDS // 60} min"
    if a == "pihole-resume":
        return "Resume Pi-hole blocking"
    if a == "run":
        return f"Run {JOBS[req['job']][0]}"
    if a == "restart":
        return f"Restart {req['name']} on {req['host']}"
    return a


def validate(req):
    a = req.get("action")
    if a in ("pihole-pause", "pihole-resume"):
        return None
    if a == "run":
        return None if req.get("job") in JOBS else "unknown job"
    if a == "restart":
        if req.get("host") not in REMOTE:
            return "unknown host"
        if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]{0,63}", req.get("name") or ""):
            return "bad container name"
        return None
    return "unknown action"


def execute(req):
    rid, what = req["id"], describe(req)
    key = (req["action"], req.get("job"), req.get("host"), req.get("name"))
    with LOCK:
        if key in RUNNING:
            write_result(rid, status="failed", what=what, output="already running", finished=now())
            return
        RUNNING.add(key)
    started = now()
    write_result(rid, status="running", what=what, started=started)
    try:
        a = req["action"]
        if a == "pihole-pause":
            ok, out = pihole_blocking(False)
        elif a == "pihole-resume":
            ok, out = pihole_blocking(True)
        elif a == "run":
            ok, out = run_job(req["job"])
        else:
            ok, out = restart(req["host"], req["name"])
    except Exception as e:
        ok, out = False, f"{type(e).__name__}: {e}"[:300]
    finally:
        with LOCK:
            RUNNING.discard(key)
    status = "ok" if ok else "failed"
    write_result(rid, status=status, what=what, output=out, started=started, finished=now())
    with open(LOG, "a") as f:
        f.write(json.dumps({"ts": now(), "id": rid, "what": what, "status": status, "from": req.get("from"),
                            "output": tail(out, 2)}) + "\n")
    print(now(), status, what, "|", tail(out, 1), flush=True)
    discord(f"{'✅' if ok else '⚠️'} **Panel action:** {what} → {status} (from the panel)"
            + (f"\n```{tail(out, 4)}```" if out and not ok else ""))


# ------------------------------------------------------------------ remote reachability

def probe():
    """Which hosts can the panel restart on right now? (written for the panel to show/hide buttons)"""
    st = {}
    for host in REMOTE:
        try:
            rc, out = remote(host, "unhealthy", timeout=20)
            st[host] = {"ok": rc == 0, "unhealthy": out.split() if rc == 0 else [],
                        "error": None if rc == 0 else tail(out, 1)}
        except Exception as e:
            st[host] = {"ok": False, "unhealthy": [], "error": type(e).__name__}
    tmp = STATUS.with_suffix(".tmp")
    tmp.write_text(json.dumps({"checked": now(), "hosts": st, "jobs": {k: v[0] for k, v in JOBS.items()},
                               "piholes": len(PIHOLES), "pause_min": PAUSE_SECONDS // 60}))
    tmp.replace(STATUS)


def main():
    for d in (QUEUE, RESULTS):
        d.mkdir(parents=True, exist_ok=True)
    print(now(), "panel-runner started", flush=True)
    last_probe = 0
    while True:
        if time.time() - last_probe > 120:
            threading.Thread(target=probe, daemon=True).start()
            last_probe = time.time()
        for f in sorted(QUEUE.glob("*.json")):
            try:
                req = json.loads(f.read_text())
            except Exception:
                f.unlink(missing_ok=True)
                continue
            f.unlink(missing_ok=True)
            if not re.fullmatch(r"[a-f0-9]{16}", str(req.get("id", ""))):
                continue
            err = validate(req)
            if err:
                write_result(req["id"], status="failed", what=str(req.get("action")), output=f"refused: {err}",
                             finished=now())
                print(now(), "refused", req.get("action"), err, flush=True)
                continue
            if req["action"] == "restart" or req["action"] == "run":
                last_probe = time.time() - 90   # re-probe ~30 s later, after it has had time to finish
            threading.Thread(target=execute, args=(req,), daemon=True).start()
        # old results: keep 2 days
        for f in RESULTS.glob("*.json"):
            if time.time() - f.stat().st_mtime > 172800:
                f.unlink(missing_ok=True)
        time.sleep(1)


if __name__ == "__main__":
    main()
