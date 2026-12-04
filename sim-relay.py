#!/usr/bin/env python3
"""Simulated-RAN relay for the FCT dashboard (Experiment 16: ns-O-RAN + FlexRIC on the GPU PC).

Runs on vigneshPC (10.42.0.92) as the login user, next to ~/ric-taap. No sudo, no GPU. Stdlib only.
It starts and stops one run of infra/exp/exp16-nsoran-es.sh (fixed presets only) and turns the files of a run
directory (~/ric-taap/run/log/<id>/) into JSON for the dashboard page:

  GET  /healthz              -> "ok"
  GET  /sim/status           -> {"active": run meta or null, "latest": run meta, "presets": {...}}
  GET  /sim/runs             -> [run meta, ...] newest first
  GET  /sim/run?id=<id>      -> one run: cells (position, switch-off state, PRB use, throughput, energy over sim time),
                                UEs (position, serving cell, SINR), events (xApp decisions, E2, handovers) and log tails
  POST /sim/start            -> body {"preset": name}; header X-Relay-Token. 202 when started, 409 when one is running
  POST /sim/stop             -> header X-Relay-Token. Stops the active run (the run script cleans up its processes)

Sim time comes from the ns-3 traces. The xApp and RIC logs carry no time, so while a run is active a watcher thread
stamps every new log line with the sim time reached at that moment and appends it to <run>/events.jsonl; runs that
were not watched show their events in log order without a time.
Only clients in RELAY_ALLOW may connect (the core host, where the dashboard runs, and this host).
The data is simulated (IMSIs are ns-3 node numbers), so reads need no token; start and stop do.
"""
import csv
import glob
import hmac
import json
import os
import re
import signal
import subprocess
import threading
import time
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HOME = os.path.expanduser("~")
BASE = os.environ.get("RIC_TAAP", os.path.join(HOME, "ric-taap"))
RUNS = os.environ.get("SIM_RUNS", os.path.join(BASE, "run", "log"))
SCRIPT = os.environ.get("SIM_SCRIPT", os.path.join(BASE, "run", "exp16-nsoran-es.sh"))
BIND = os.environ.get("RELAY_BIND", "10.42.0.92")
PORT = int(os.environ.get("RELAY_PORT", "8095"))
TOKEN_FILE = os.environ.get("RELAY_TOKEN_FILE", os.path.join(BASE, "run", "relay.token"))
ALLOW = set(os.environ.get("RELAY_ALLOW", "10.42.0.2,10.42.0.1,127.0.0.1").split(","))
# Fixed presets: about 80 s of wall time per simulated second (measured 2026-12-04); the first xApp decision
# (handover, then switch-off) came at 1.6-3.2 s of sim time in our runs.
PRESETS = {
    "es-5s": {"label": "Energy saving, 5 s simulated (about 7 min)", "SIM": "5", "WALL": "900", "INDP": "0.1"},
    "es-10s": {"label": "Energy saving, 10 s simulated (about 15 min)", "SIM": "10", "WALL": "1800", "INDP": "0.1"},
}
ID_RE = re.compile(r"^\d{8}T\d{6}Z$")
STEP = 0.1                     # sim seconds per series point (the scenario's KPM and print period)
START_LOCK = threading.Lock()


def now_iso():
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


def read_meta(rid):
    try:
        with open(os.path.join(RUNS, rid, "run.json")) as f:
            m = json.load(f)
    except (OSError, ValueError):
        m = {"id": rid, "state": "unknown"}
    if m.get("state") in ("starting", "running"):
        pid = m.get("pid")
        alive = False
        if pid:
            try:
                os.kill(int(pid), 0)
                alive = True
            except (OSError, ValueError):
                pass
        if pid and not alive:
            m["state"] = "lost"   # the run script died without writing its end state
        if not pid and time.time() - m.get("started", 0) > 60:
            m["state"] = "lost"
    m["wall"] = int(time.time() - m["started"]) if m.get("started") else None
    return m


def run_ids():
    return sorted((os.path.basename(d) for d in glob.glob(os.path.join(RUNS, "*")) if ID_RE.match(os.path.basename(d))),
                  reverse=True)


def active_run():
    for rid in run_ids()[:3]:
        m = read_meta(rid)
        if m.get("state") in ("starting", "running"):
            return m
    return None


def num(v):
    try:
        x = float(v)
        return x if x == x else None
    except (TypeError, ValueError):
        return None


class Tail:
    """Reads only the lines appended to a file since the last call (CSV with a header, or plain text)."""

    def __init__(self, path, header=True):
        self.path, self.header, self.off, self.part, self.cols = path, header, 0, b"", None

    def lines(self):
        try:
            with open(self.path, "rb") as f:
                f.seek(self.off)
                data = f.read()
        except OSError:
            return []
        self.off += len(data)
        data = self.part + data
        cut = data.rfind(b"\n") + 1
        self.part = data[cut:]
        return [l.decode("utf-8", "replace") for l in data[:cut].splitlines()]

    def rows(self):
        out = []
        for row in csv.reader(self.lines()):
            if self.header and self.cols is None:
                self.cols = [c.strip() for c in row]
                continue
            out.append(row)
        return out

    def col(self, prefix):
        for i, c in enumerate(self.cols or []):
            if c.startswith(prefix):
                return i
        return None


EVENT_RULES = [   # (source, regex, kind, text) for log lines worth showing on the timeline
    ("ric", re.compile(r"E2 SETUP-REQUEST rx .*Node ID (\d+)"), "e2", "E2 setup from node {0}"),
    ("xapp", re.compile(r"Successfully subscribed to RAN_FUNC_ID (\d+)"), "sub", "KPM subscription accepted (RAN function {0})"),
    ("xapp", re.compile(r"Cell (\d+) marked for shutdown"), "decide", "xApp: cell {0} marked for shutdown"),
    ("xapp", re.compile(r"Selected Target Cell: (\d+) \(SINR: ([-\d.]+) dB\)"), "decide", "xApp: target cell {0} (SINR {1} dB)"),
    ("xapp", re.compile(r"No suitable target cell found"), "decide", "xApp: no target cell above -10 dB yet"),
    ("xapp", re.compile(r"Send Handover Control message to move IMSI (\d+) from cellId (\d+) to target cellId (\d+)"),
     "control", "RC control: hand UE {0} from cell {1} to cell {2}"),
    ("xapp", re.compile(r"Send switch off Control message to switch off cell (\d+)"), "control", "RC control: switch off cell {0}"),
    ("ric", re.compile(r"CONTROL ACKNOWLEDGE rx"), "ack", "CONTROL ACK from the E2 node"),
]


class Run:
    """Parsed state of one run directory, updated incrementally."""

    def __init__(self, rid):
        self.rid, self.dir = rid, os.path.join(RUNS, rid)
        self.lock = threading.Lock()
        self.sim_now = 0.0
        self.cells = {}            # id -> {"id", "kind", "x", "y", "es": {t: state}, "ec": {t: value}}
        self.kpm = {}              # cell -> {t: {"prb": %, "bytes": n, "ues": set()}} (cell values repeat on every UE row)
        self.energy = {}           # cell -> {bin: NetEnergy}
        self.ues = {}              # imsi -> {t: [x, y, cell]}
        self.sinr = {}             # imsi -> {t: (serving cell, SINR dB)}
        self.handovers = []        # [t, imsi, cell]
        self.tails = {}
        self.logs = {"xapp": [], "ric": []}
        self.stamps = {}           # (src, n) -> [sim t, wall]
        self.first = True          # lines already there when the relay first reads a run get no time (not seen live)
        try:
            with open(os.path.join(self.dir, "events.jsonl")) as f:
                for line in f:
                    e = json.loads(line)
                    self.stamps[(e["src"], e["n"])] = [e["t"], e["wall"]]
        except (OSError, ValueError, KeyError):
            pass

    def tail(self, name, header=True):
        if name not in self.tails:
            self.tails[name] = Tail(os.path.join(self.dir, name), header)
        return self.tails[name]

    def refresh(self, live):
        with self.lock:
            self._positions("gnbs.txt", "nr")
            self._positions("enbs.txt", "lte")
            self._ue_positions()
            for p in glob.glob(os.path.join(self.dir, "du-cell-*.txt")):
                self._du(os.path.basename(p))
            for p in glob.glob(os.path.join(self.dir, "cu-cp-cell-*.txt")):
                self._cucp(os.path.basename(p))
            for p in glob.glob(os.path.join(self.dir, "energyfilecell*.csv")):
                self._energy(os.path.basename(p))
            for line in self.tail("EnbHandoverEndStats.txt", header=False).lines():
                p = line.split()           # time, IMSI, new RNTI, target cell
                if len(p) >= 4 and num(p[0]) is not None:
                    self.handovers.append([round(num(p[0]), 2), p[1], p[3]])
            self._logs(live and not self.first)
            self.first = False

    def _positions(self, name, kind):
        t = self.tail(name)
        for r in t.rows():
            if len(r) < 7:
                continue      # the first row only names the simulation (no cell); LTE rows have 7 fields, NR rows 9
            ts, cid, x, y, simid, es, ec = (num(v) for v in r[:7])
            if None in (ts, cid, simid):
                continue
            st = round((ts - simid) / 1000.0, 1)
            self.sim_now = max(self.sim_now, st)
            c = self.cells.setdefault(int(cid), {"id": int(cid), "kind": kind, "x": x, "y": y, "es": {}, "ec": {}})
            c["x"], c["y"] = x, y
            c["es"][st] = int(es or 0)
            c["ec"][st] = ec

    def _ue_positions(self):
        t = self.tail("ue_position.txt")
        for r in t.rows():
            if len(r) < 7:
                continue
            ts, uid, x, y, cell, simid = num(r[0]), r[1], num(r[2]), num(r[3]), num(r[5]), num(r[6])
            if None in (ts, simid):
                continue
            st = round((ts - simid) / 1000.0, 1)
            self.sim_now = max(self.sim_now, st)
            self.ues.setdefault(uid, {})[st] = [x, y, int(cell) if cell is not None else None]

    def _du(self, name):
        t = self.tail(name)
        cell = int(re.search(r"(\d+)", name).group(1))
        rows = t.rows()
        if not t.cols:
            return
        it, iu = t.col("timestamp"), t.col("ueImsiComplete")
        iprb, ivol = t.col("dlPrbUsage"), t.col("QosFlow.PdcpPduVolumeDL_Filter")
        for r in rows:
            if len(r) != len(t.cols):
                continue      # plmId is raw bytes and may contain a comma; skip such a row
            st = num(r[it])
            if st is None:
                continue
            st = round(st / 1000.0, 1)
            k = self.kpm.setdefault(cell, {}).setdefault(st, {"prb": None, "bytes": None, "ues": set()})
            k["prb"] = num(r[iprb])          # cell-level: the same on every UE row of this report
            k["bytes"] = num(r[ivol])
            k["ues"].add(r[iu])

    def _cucp(self, name):
        t = self.tail(name)
        rows = t.rows()
        if not t.cols:
            return
        it, iue, isc, isinr = t.col("timestamp"), t.col("UE (imsi)"), t.col("L3 serving Id"), t.col("L3 serving SINR")
        for r in rows:
            if len(r) < len(t.cols):
                continue
            st, sinr, sc = num(r[it]), num(r[isinr]), num(r[isc])
            if st is None or sinr is None:
                continue
            self.sinr.setdefault(str(int(num(r[iue]) or 0)), {})[round(st / 1000.0, 1)] = (int(sc or 0), round(sinr, 1))

    def _energy(self, name):
        t = self.tail(name)
        cell = int(re.search(r"(\d+)", name).group(1))
        e = self.energy.setdefault(cell, {})
        for r in t.rows():
            if len(r) < 2:
                continue
            st, net = num(r[0]), num(r[1])
            if st is None or net is None:
                continue
            e[int(st / STEP)] = net   # last value in each 0.1 s bin

    def _logs(self, live):
        new = []
        for src, name in (("xapp", "xapp.log"), ("ric", "ric.log")):
            for line in self.tail(name, header=False).lines():
                n = len(self.logs[src])
                self.logs[src].append(line)
                if (src, n) not in self.stamps and live:
                    self.stamps[(src, n)] = [self.sim_now, int(time.time())]
                    new.append({"src": src, "n": n, "t": self.sim_now, "wall": int(time.time())})
        if new:
            try:
                with open(os.path.join(self.dir, "events.jsonl"), "a") as f:
                    for e in new:
                        f.write(json.dumps(e) + "\n")
            except OSError:
                pass

    def events(self):
        out = []
        for src in ("ric", "xapp"):
            for n, line in enumerate(self.logs[src]):
                for s, rx, kind, text in EVENT_RULES:
                    m = rx.search(line) if s == src else None
                    if m:
                        t = self.stamps.get((src, n))
                        out.append({"t": t[0] if t else None, "wall": t[1] if t else None, "src": src, "n": n,
                                    "kind": kind, "text": text.format(*m.groups())})
                        break
        for t, imsi, cell in self.handovers:
            out.append({"t": t, "wall": None, "src": "ns3", "n": 0, "kind": "handover", "text": f"ns-3: UE {imsi} handover to cell {cell} complete"})
        for c in self.cells.values():
            prev = 0
            for t in sorted(c["es"]):
                if c["es"][t] != prev:
                    out.append({"t": t, "wall": None, "src": "ns3", "n": 0, "kind": "es",
                                "text": f"ns-3: cell {c['id']} " + ("switched off" if c["es"][t] else "back on")})
                    prev = c["es"][t]
        timed = sorted((e for e in out if e["t"] is not None), key=lambda e: (e["t"], e["src"] != "ns3", e["n"]))
        merged = []                  # repeated lines in a row (5 subscriptions, "no target" per report) -> one line "x N"
        for e in timed + [e for e in out if e["t"] is None]:
            p = merged[-1] if merged else None
            if p and p["kind"] == e["kind"] and p["text"] == e["text"] and p["src"] == e["src"]:
                p["count"] = p.get("count", 1) + 1
                continue
            merged.append(e)
        for e in merged:
            if e.get("count"):
                e["text"] += f" (x{e['count']})"
        return merged

    def json(self, indp=0.1):
        with self.lock:
            n = int(round(self.sim_now / STEP)) + 1
            ts = [round(i * STEP, 1) for i in range(n)]
            cells = []
            for cid in sorted(set(self.cells) | set(self.kpm) | set(self.energy)):
                c = self.cells.get(cid, {"id": cid, "kind": "nr", "x": None, "y": None, "es": {}, "ec": {}})
                k, e = self.kpm.get(cid, {}), self.energy.get(cid, {})
                es, prev_e, last_es = [], None, 0
                prb, thr, ues, power = [], [], [], []
                for i, t in enumerate(ts):
                    last_es = c["es"].get(t, last_es)
                    es.append(last_es)
                    kk = k.get(t)
                    prb.append(kk["prb"] if kk else None)
                    thr.append(round(kk["bytes"] * 8 / indp / 1e6, 2) if kk and kk["bytes"] is not None else None)
                    ues.append(len(kk["ues"]) if kk else None)
                    v = e.get(i)
                    full = i < n - 1      # the newest bin is still filling (or cut at the end): no power for it
                    power.append(round((v - prev_e) / STEP, 2) if full and v is not None and prev_e is not None else None)
                    if v is not None:
                        prev_e = v
                cells.append({"id": cid, "kind": c["kind"], "x": c["x"], "y": c["y"], "es": es,
                              "prbPct": prb, "thrMbps": thr, "ues": ues, "power": power,
                              "energy": round(e[max(e)], 1) if e else None})
            ues = []
            for imsi in sorted(self.ues, key=lambda s: int(s) if s.isdigit() else 0):
                pos, sn = self.ues[imsi], self.sinr.get(imsi, {})
                last, lsn, xs, ys, cs, ss = None, None, [], [], [], []
                for t in ts:
                    last = pos.get(t, last)
                    lsn = sn.get(t, lsn)
                    xs.append(last[0] if last else None); ys.append(last[1] if last else None)
                    cs.append(last[2] if last else None); ss.append(lsn[1] if lsn else None)
                ues.append({"imsi": imsi, "x": xs, "y": ys, "cell": cs, "sinr": ss})
            return {"t": ts, "simNow": self.sim_now, "cells": cells, "ues": ues, "events": self.events(),
                    "xappTail": self.logs["xapp"][-60:], "ricTail": self.logs["ric"][-30:]}


CACHE = {}
CACHE_LOCK = threading.Lock()


def get_run(rid, live):
    with CACHE_LOCK:
        r = CACHE.get(rid)
        if r is None:
            r = CACHE[rid] = Run(rid)
            for old in sorted(CACHE)[:-4]:   # keep the newest few parsed runs in memory
                CACHE.pop(old, None)
    r.refresh(live)
    return r


def watcher():
    """Stamp the log lines of the active run with sim time even when nobody has the page open."""
    while True:
        try:
            a = active_run()
            if a and a.get("state") == "running":
                get_run(a["id"], live=True)
        except Exception as e:   # keep watching; report once per failure
            print(f"{now_iso()} watcher: {type(e).__name__}: {e}", flush=True)
        time.sleep(1.0)


def token_ok(given):
    try:
        with open(TOKEN_FILE) as f:
            want = f.read().strip()
    except OSError:
        return False
    return bool(want) and hmac.compare_digest(given.encode(), want.encode())


def start(preset):
    p = PRESETS[preset]
    env = dict(os.environ, SIM=p["SIM"], WALL=p["WALL"], INDP=p["INDP"], PRESET=preset)
    subprocess.Popen(["bash", SCRIPT], env=env, cwd=BASE, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                     stderr=subprocess.DEVNULL, start_new_session=True)


class H(BaseHTTPRequestHandler):
    def send(self, code, obj, ctype="application/json"):
        b = obj.encode() if isinstance(obj, str) else json.dumps(obj, separators=(",", ":")).encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(b)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(b)

    def log_message(self, *a):
        pass

    def allowed(self):
        if self.client_address[0] in ALLOW:
            return True
        self.send(403, {"error": "client not allowed"})
        return False

    def do_GET(self):
        if not self.allowed():
            return
        url = urllib.parse.urlparse(self.path)
        q = urllib.parse.parse_qs(url.query)
        if url.path == "/healthz":
            return self.send(200, "ok", "text/plain")
        if url.path == "/sim/status":
            ids = run_ids()
            return self.send(200, {"active": active_run(), "latest": read_meta(ids[0]) if ids else None,
                                   "presets": {k: v["label"] for k, v in PRESETS.items()}})
        if url.path == "/sim/runs":
            runs = [read_meta(r) for r in run_ids()[:30]]   # runs from before run.json (EXP-16 first runs) have no traces here
            return self.send(200, {"runs": [m for m in runs if m.get("state") != "unknown"]})
        if url.path == "/sim/run":
            rid = (q.get("id") or [""])[0]
            if not ID_RE.match(rid) or not os.path.isdir(os.path.join(RUNS, rid)):
                return self.send(404, {"error": "no such run"})
            m = read_meta(rid)
            d = get_run(rid, live=m.get("state") == "running").json(num(m.get("indicationPeriodicity")) or 0.1)
            d["meta"] = m
            return self.send(200, d)
        self.send(404, {"error": "not found"})

    def do_POST(self):
        if not self.allowed():
            return
        if self.path not in ("/sim/start", "/sim/stop"):
            return self.send(404, {"error": "not found"})
        if not token_ok(self.headers.get("X-Relay-Token", "")):
            return self.send(401, {"error": "token"})
        try:
            n = int(self.headers.get("Content-Length", "0"))
            body = json.loads(self.rfile.read(min(n, 1024)) or b"{}")
        except (ValueError, TypeError):
            return self.send(400, {"error": "bad request"})
        if self.path == "/sim/stop":
            a = active_run()
            if not a or not a.get("pid"):
                return self.send(409, {"error": "no run is active"})
            try:
                os.kill(int(a["pid"]), signal.SIGTERM)
            except (OSError, ValueError) as e:
                return self.send(409, {"error": f"could not stop: {e}"})
            print(f"{now_iso()} stop {a['id']}", flush=True)
            return self.send(202, {"stopping": a["id"]})
        preset = body.get("preset")
        if preset not in PRESETS:
            return self.send(400, {"error": "unknown preset", "presets": list(PRESETS)})
        with START_LOCK:
            if active_run():
                return self.send(409, {"error": "a run is active; stop it first"})
            start(preset)
            for _ in range(30):              # wait until the script has written run.json (a second or two)
                a = active_run()
                if a:
                    break
                time.sleep(0.2)
        print(f"{now_iso()} start {preset} -> {a['id'] if a else '?'}", flush=True)
        return self.send(202, {"started": preset, "id": a["id"] if a else None})


if __name__ == "__main__":
    os.makedirs(RUNS, exist_ok=True)
    threading.Thread(target=watcher, daemon=True).start()
    print(f"{now_iso()} sim relay on {BIND}:{PORT}, runs in {RUNS}, clients {sorted(ALLOW)}", flush=True)
    ThreadingHTTPServer((BIND, PORT), H).serve_forever()
