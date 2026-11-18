#!/usr/bin/env python3
"""Helper for Demo D3 (TelecomGPT-R1 on the edge, reasoning over live KPIs).

Subcommands:
  snap OUT              read the dashboard API, write the documented subset as JSON
  prompt A B OUT        write the fixed prompt built from two snapshots
  grade A B ANSWER LAT  grade one answer against the injected change; prints one JSON line

The subset is fixed on purpose: the demo compares two unlabelled snapshots and the
grading must not depend on fields that are not in the prompt.
"""
import json
import re
import sys
import urllib.request

STATE = "http://10.42.0.2:30880/api/state"
KPI = "http://10.42.0.2:30880/api/kpi"
KPI_IDS = ("gnb", "ran_ue", "reg_subs", "pdu_sessions")
UE_FIELDS = ("rsrp", "cqi", "mcsDl", "blerDl", "snrPucch")
CHAN_FIELDS = ("sinrUe", "rsrpUe")
METRICS = ("rsrp", "cqi", "mcsDl", "blerDl", "snrPucch", "sinrUe")
ALLOWED = ("noise:off", "noise:clean", "noise:moderate", "noise:poor",
           "profile:bw-24", "profile:bw-51", "profile:bw-106", "profile:bw-273",
           "rerun:speedtest-dl")
LATENCY_LIMIT_S = 120.0


def get(url):
    with urllib.request.urlopen(url, timeout=15) as r:
        return json.load(r)


def snapshot():
    st = get(STATE)
    kp = get(KPI)
    ran = st.get("ran") or {}
    ue = (ran.get("ueStats") or [{}])[0]
    chan = ran.get("ueChan") or {}
    kpis = {k["id"]: k.get("value") for k in kp.get("kpis", [])}
    return {
        "radioMode": st.get("radioMode"),
        "kpis": {k: kpis.get(k) for k in KPI_IDS},
        "ue": {k: ue.get(k) for k in UE_FIELDS},
        "ueChan": {k: chan.get(k) for k in CHAN_FIELDS},
    }


def cmd_snap(out):
    with open(out, "w") as f:
        json.dump(snapshot(), f, indent=1)
    return 0


def cmd_prompt(a_path, b_path, out):
    a = json.load(open(a_path))
    b = json.load(open(b_path))
    prompt = (
        "You are a 5G RAN analyst. Snapshots A and B describe the same cell and the same UE\n"
        "at two moments. Exactly one radio condition changed between them.\n"
        "Only the JSON below is ground truth; do not quote any other number.\n\n"
        "A: " + json.dumps(a, sort_keys=True) + "\n"
        "B: " + json.dumps(b, sort_keys=True) + "\n\n"
        "Allowed actions (choose exactly one):\n"
        "  noise:off, noise:clean, noise:moderate, noise:poor,\n"
        "  profile:bw-24, profile:bw-51, profile:bw-106, profile:bw-273,\n"
        "  rerun:speedtest-dl\n\n"
        "CRITICAL: Output MUST be valid JSON on a single line. No markdown, no prose, no explanation.\n"
        "Output format: {\"metric\":\"one of rsrp,cqi,mcsDl,blerDl,snrPucch,sinrUe\","
        "\"diagnosis\":\"at most 40 words\",\"action\":\"one allowed action\","
        "\"evidence\":[\"<field>=<value from A or B>\"]}"
    )
    open(out, "w").write(prompt)
    return 0


def _num(v):
    return None if v is None or isinstance(v, bool) else float(v)


def payload_numbers(*objs):
    acc = set()

    def walk(x):
        if isinstance(x, dict):
            for v in x.values():
                walk(v)
        elif isinstance(x, list):
            for v in x:
                walk(v)
        elif isinstance(x, bool) or x is None:
            return
        elif isinstance(x, (int, float)):
            acc.add(float(x))

    for o in objs:
        walk(o)
    return acc


def supported(x, values):
    for v in values:
        if abs(x - v) <= max(0.1, 0.02 * abs(v)):
            return True
    return False


def norm_metric(s):
    if not isinstance(s, str):
        return ""
    s = s.strip().lower()
    alias = {"sinr": "sinrUe", "sinrue": "sinrUe", "snr": "snrPucch", "snrpucch": "snrPucch",
             "mcs": "mcsDl", "mcsdl": "mcsDl", "bler": "blerDl", "blerdl": "blerDl",
             "rsrp": "rsrp", "cqi": "cqi"}
    return alias.get(s, s)


def ground_truth(a, b):
    moved, stable = [], []
    for m in METRICS:
        if m in a["ueChan"]:
            va, vb = _num(a["ueChan"].get(m)), _num(b["ueChan"].get(m))
        else:
            va, vb = _num(a["ue"].get(m)), _num(b["ue"].get(m))
        if va is None or vb is None:
            continue
        rel = abs(vb - va) / max(abs(va), 1e-9)
        item = {"metric": m, "relative_change": round(rel, 3), "from": va, "to": vb}
        # A metric counts as moved if it changed by >=5% or by a visible absolute step.
        changed = rel >= 0.05 or abs(vb - va) >= 0.5
        (moved if changed else stable).append(item)
    moved.sort(key=lambda x: x["relative_change"], reverse=True)
    primary = moved[0]["metric"] if moved else ""
    return {"moved": [x["metric"] for x in moved], "primary": primary,
            "clear": bool(moved), "detail": moved + stable}


def cmd_grade(a_path, b_path, answer_path, latency):
    a = json.load(open(a_path))
    b = json.load(open(b_path))
    try:
        d = json.load(open(answer_path))
    except Exception:  # empty or missing answer (curl timeout): grade it as a failed rep, do not crash
        d = {}
    # Handle both Ollama format (d["message"]) and llama.cpp/OpenAI format (d["choices"][0]["message"])
    if "choices" in d and len(d["choices"]) > 0:
        msg = d["choices"][0].get("message", {})
        reason = d["choices"][0].get("finish_reason")
    else:
        msg = d.get("message", {})
        reason = d.get("done_reason")
    content = (msg.get("content") or "").strip()
    latency = float(latency)

    parsed, parse_err = None, None
    try:
        parsed = json.loads(content)
    except Exception as e:  # noqa: BLE001
        m = re.search(r"\{.*\}", content, re.S)
        if m:
            try:
                parsed = json.loads(m.group(0))
            except Exception as e2:  # noqa: BLE001
                parse_err = str(e2)
        else:
            parse_err = str(e)

    gt = ground_truth(a, b)
    metric = norm_metric((parsed or {}).get("metric"))
    action = str((parsed or {}).get("action") or "").strip().lower()

    c1 = bool(gt["clear"] and metric in gt["moved"])
    c2 = action in ALLOWED and action in ("noise:off", "noise:clean")
    c3 = latency <= LATENCY_LIMIT_S and reason == "stop" and bool(content)
    nums = [float(x) for x in re.findall(r"-?\d+(?:\.\d+)?", re.sub(r"\b\d+G\b|\b3GPP\b", " ", content))]
    vals = payload_numbers(a, b)
    unsupported = [x for x in nums if not supported(x, vals)]
    c4 = len(unsupported) == 0

    out = {"c1": c1, "c2": c2, "c3": c3, "c4": c4,
           "gt": gt, "metric": metric, "action": action,
           "latency_s": round(latency, 1), "done_reason": reason,
           "unsupported_numbers": unsupported, "parse_error": parse_err,
           "diagnosis": (parsed or {}).get("diagnosis"), "content": content}
    print(json.dumps(out))
    return 0


def main(argv):
    if len(argv) < 2:
        print(__doc__, file=sys.stderr)
        return 2
    cmd = argv[1]
    if cmd == "snap" and len(argv) == 3:
        return cmd_snap(argv[2])
    if cmd == "prompt" and len(argv) == 5:
        return cmd_prompt(argv[2], argv[3], argv[4])
    if cmd == "grade" and len(argv) == 6:
        return cmd_grade(argv[2], argv[3], argv[4], argv[5])
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
