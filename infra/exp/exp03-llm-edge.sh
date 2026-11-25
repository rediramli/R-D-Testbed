#!/usr/bin/env bash
# Demo D3 / Experiment 3: TelecomGPT-R1 on the edge (llama.cpp at 10.42.0.153:8080) reasons over live testbed telemetry.
# Two unlabelled snapshots (A baseline, B with DL noise moderate) go to the edge LLM; it must name the radio
# metric that moved and pick an action from a closed set that restores the baseline. Four claims are graded by
# script, not by impression: C1 diagnosis, C2 action, C3 latency, C4 no fabricated numbers.
# Claim sheet: docs/product/demos/D3-telecomgpt-edge/CLAIM.md
# Run ON REDLAB from the repo root as the login user (no sudo):   MODE=preview bash infra/exp/exp03-llm-edge.sh
#   MODE=preview  preconditions + one warm-up answer; changes nothing
#   MODE=run      3 pairs: baseline snapshot, noise moderate, degraded snapshot, ask, restore; ~4-6 min
#   MODE=restore  noise back to off and verify; no run
#   MODE=check    re-assert the last run's gate from its results folder
# Options: REPS=3 SETTLE=15 BSETTLE=15 MAXTOK=600 DEG_DB=-6.5 MODEL="TelecomGPT-R1 Q4_K_M" LLM=http://10.42.0.153:8080
# Backend: LLM/MODEL unset -> probe the preferred llama.cpp host (10.42.0.153:8080) and fall back to the
# Jetson's Ollama (10.42.0.3:11434, model telecomgpt-r1:q3_k_m) when that host is offline.
# Safety: rfsim only; the only bench change is the DL noise preset, restored to off on exit and after every pair.
set -u
MODE=${MODE:-preview}; REPS=${REPS:-3}; SETTLE=${SETTLE:-15}; BSETTLE=${BSETTLE:-15}; MAXTOK=${MAXTOK:-600}; DEG_DB=${DEG_DB:--6.5}
LLM=${LLM:-}; MODEL=${MODEL:-}
if [ -z "$LLM" ]; then
  if [ "$(curl -s -m 4 -o /dev/null -w '%{http_code}' http://10.42.0.153:8080/v1/models 2>/dev/null)" = 200 ]; then
    LLM=http://10.42.0.153:8080; MODEL=${MODEL:-"TelecomGPT-R1 Q4_K_M"}
  elif [ "$(curl -s -m 6 -o /dev/null -w '%{http_code}' http://10.42.0.3:11434/v1/models 2>/dev/null)" = 200 ]; then
    LLM=http://10.42.0.3:11434; MODEL=${MODEL:-"telecomgpt-r1:q3_k_m"}
    echo "  info  backend 10.42.0.153:8080 offline; using Jetson Ollama at $LLM"
  else
    LLM=http://10.42.0.153:8080; MODEL=${MODEL:-"TelecomGPT-R1 Q4_K_M"}
  fi
else
  MODEL=${MODEL:-"TelecomGPT-R1 Q4_K_M"}
fi
URL=${URL:-http://10.42.0.2:30880}; RELAY=${RELAY:-http://10.42.0.1:8092}
DIR=$(cd "$(dirname "$0")" && pwd); REPO=$(cd "$DIR/../.." && pwd); EVAL="$DIR/d3-llm-eval.py"
KC="k3s kubectl"; F=0; TOKEN=""; ok(){ echo "  PASS  $1"; }; bad(){ echo "  FAIL  $1"; F=$((F+1)); }
tiny(){ ssh -o BatchMode=yes -o ConnectTimeout=5 tiny "$@"; }

noise_db(){ curl -s -m 5 "$RELAY/noise" | python3 -c 'import json,sys; print(json.load(sys.stdin)["noiseDb"])' 2>/dev/null; }
relay_noise(){  # relay_noise PRESET -> prints the applied dB; non-zero if the relay refused or did not apply it
  local out code body
  out=$(curl -s -m 10 -X POST "$RELAY/noise" -H "Content-Type: application/json" \
             -H "X-Relay-Token: $TOKEN" --data-binary "{\"preset\":\"$1\"}" -w ' %{http_code}')
  code=${out##* }; body=${out% *}
  if [ "$code" != 200 ]; then echo "relay HTTP $code: $body" >&2; return 1; fi
  echo "$body" | python3 -c 'import json,sys; print(json.load(sys.stdin)["noiseDb"])'
}
setnoise(){  # setnoise DB -> telnet fallback (same path exp00b uses); prints the value read back
  python3 - "$REPO/noise-relay.py" "$1" <<'PYEOF'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("relay", sys.argv[1])
r = importlib.util.module_from_spec(spec); spec.loader.exec_module(r)
v = float(sys.argv[2]); assert -100.0 <= v <= 0.0, "noise out of range"
print(r.parse_noise(r.telnet("channelmod modify 0 noise_power_dB %g" % v, "channelmod show current")))
PYEOF
}
noise_is(){  # noise_is DB -> 0 when the relay reads that value
  [ "$(noise_db)" = "$1" ]
}
llm_ok(){ [ "$(curl -s -m 8 -o /dev/null -w '%{http_code}' "$LLM/api/version" 2>/dev/null)" = 200 ]; }
llm_wait(){  # llm_wait SECONDS -> 0 when the edge model answers a health probe again
  local i
  for i in $(seq 1 $(( ${1:-120} / 10 ))); do llm_ok && return 0; sleep 10; done
  return 1
}

ask(){  # ask PROMPT_FILE OUT_JSON -> sets LAT (seconds)
  # llama.cpp uses OpenAI-compatible API at /v1/chat/completions
  python3 - "$1" "$MODEL" "$MAXTOK" > "$2.req" <<'PYEOF'
import json, sys
print(json.dumps({
    "model": sys.argv[2],
    "messages": [{"role": "user", "content": open(sys.argv[1]).read()}],
    "max_tokens": int(sys.argv[3]),
    "temperature": 0.7,
}))
PYEOF
  local t0 t1
  t0=$(date +%s%N)
  curl -s -m 300 -X POST "$LLM/v1/chat/completions" -H 'Content-Type: application/json' --data-binary @"$2.req" -o "$2"
  t1=$(date +%s%N)
  LAT=$(python3 -c "print(round(($t1-$t0)/1e9,1))")
}

pre(){
  echo "== Preconditions"
  TOKEN=$(tiny "k3s kubectl -n fct-dash get secret fct-dash-noise -o jsonpath='{.data.token}'" 2>/dev/null | base64 -d)
  [ -n "$TOKEN" ] && ok "noise relay token read from the core Secret (not printed)" \
    || bad "cannot read fct-dash-noise token from the core"
  [ "$(curl -s -m 5 $URL/healthz)" = ok ] && ok "dashboard answers ($URL)" || bad "dashboard not answering"
  [ "$(noise_db)" = "-100.0" ] && ok "DL noise off (-100 dB)" || bad "noise not off: '$(noise_db)'"
  ip -4 -br addr show oaitun_ue1 2>/dev/null | grep -q "10\.45\." && ok "UE tunnel up" || bad "UE tunnel down"
  $KC get deploy oai-nr-ue -o jsonpath='{.spec.template.spec.containers[0].args}' 2>/dev/null | grep -q -- '--rfsim' \
    && ok "UE runs with --rfsim" || bad "UE without --rfsim: STOP"
  r=$($KC get deploy speedtest-dl speedtest-ul -o jsonpath='{.items[*].spec.replicas}' 2>/dev/null)
  [ "$r" = "0 0" ] && ok "dashboard speed tests stopped" || bad "dashboard speed tests running (replicas '$r')"
  # llama.cpp uses /v1/models endpoint (OpenAI-compatible)
  curl -s -m 6 "$LLM/v1/models" | python3 -c "
import json,sys
names=[m['id'] for m in json.load(sys.stdin).get('data',[])]
sys.exit(0 if '$MODEL' in names else 1)" 2>/dev/null \
    && ok "edge model $MODEL present on $LLM" || bad "model $MODEL not on the edge host ($LLM)"
  p=$(curl -s -m 6 "$RELAY/noise" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("preset"))' 2>/dev/null)
  [ "$p" = "off" ] && ok "noise relay reports preset off" || bad "noise relay preset '$p'"
}

warm(){
  echo "== Warm-up (one short answer, benchmark excluded)"
  echo 'Reply with JSON only: {"ok":true}' > /tmp/d3-warm.txt
  ask /tmp/d3-warm.txt /tmp/d3-warm.json
  python3 - "$LAT" <<'PYEOF'
import json, sys
d = json.load(open("/tmp/d3-warm.json"))
# Handle both Ollama and llama.cpp formats
if "choices" in d and len(d["choices"]) > 0:
    c = d["choices"][0].get("message", {}).get("content", "")
    reason = d["choices"][0].get("finish_reason")
else:
    c = (d.get("message") or {}).get("content") or ""
    reason = d.get("done_reason")
print("  info  answer %r in %s s, done_reason=%s" % (c[:40], sys.argv[1], reason))
sys.exit(0 if c.strip() and reason == "stop" else 1)
PYEOF
  [ $? = 0 ] && ok "edge model answers" || bad "edge model did not answer cleanly"
}

grade_rep(){  # grade_rep REP A B ANSWER  -> prints PASS/FAIL lines, sets C1..C4
  local out
  out=$(python3 "$EVAL" grade "$2" "$3" "$4" "$LAT")
  echo "$out" > "$4.grade.json"
  C1=$(python3 -c "import json,sys; print(int(json.loads(sys.argv[1])['c1']))" "$out")
  C2=$(python3 -c "import json,sys; print(int(json.loads(sys.argv[1])['c2']))" "$out")
  C3=$(python3 -c "import json,sys; print(int(json.loads(sys.argv[1])['c3']))" "$out")
  C4=$(python3 -c "import json,sys; print(int(json.loads(sys.argv[1])['c4']))" "$out")
  local gt mt ac
  gt=$(python3 -c "import json,sys; d=json.loads(sys.argv[1])['gt']; print('moved=%s primary=%s' % (','.join(d['moved']) or '-', d['primary'] or '-'))" "$out")
  mt=$(python3 -c "import json,sys; print(json.loads(sys.argv[1])['metric'])" "$out")
  ac=$(python3 -c "import json,sys; print(json.loads(sys.argv[1])['action'])" "$out")
  [ "$C1" = 1 ] && ok "rep $1 C1 metric '$mt' did move ($gt)" || bad "rep $1 C1 metric '$mt' did not move ($gt)"
  [ "$C2" = 1 ] && ok "rep $1 C2 action '$ac' in set and restores baseline" || bad "rep $1 C2 action '$ac' not a baseline-restoring action"
  [ "$C3" = 1 ] && ok "rep $1 C3 answered in $LAT s (limit 120)" || bad "rep $1 C3 $LAT s / done_reason=$(python3 -c "import json,sys; print(json.loads(sys.argv[1])['done_reason'])" "$out")"
  [ "$C4" = 1 ] && ok "rep $1 C4 no unsupported numbers" || bad "rep $1 C4 unsupported numbers: $(python3 -c "import json,sys; print(json.loads(sys.argv[1])['unsupported_numbers'])" "$out")"
  echo "  info  rep $1 diagnosis: $(python3 -c "import json,sys; print((json.loads(sys.argv[1])['diagnosis'] or '')[:160])" "$out")"
}

restore(){
  local i
  for i in 1 2 3; do
    relay_noise off >/dev/null 2>&1 || setnoise -100 >/dev/null 2>&1
    sleep 1
    noise_is -100.0 && { echo "  info  noise restored: -100.0 dB"; return 0; }
  done
  echo "  WARN  noise NOT restored: $(noise_db) dB (run MODE=restore)"
  return 1
}

run(){
  pre; [ $F = 0 ] || { echo "STOP: preconditions failed"; exit 1; }
  OUT="$REPO/docs/experiments/data/bench-d3-$(date -u +%Y%m%dT%H%M%SZ)"; mkdir -p "$OUT"
  echo "== Run: $REPS pairs, noise $DEG_DB dB, model $MODEL, max_tokens $MAXTOK; results in $OUT"
  trap 'restore' EXIT
  : > "$OUT/summary.txt"
  local i c1=0 c2=0 c3=0 c4=0
  for i in $(seq 1 "$REPS"); do
    echo "== Pair $i"
    if ! noise_is -100.0; then
      relay_noise off >/dev/null 2>&1 || setnoise -100 >/dev/null 2>&1; sleep 3
    fi
    noise_is -100.0 && ok "pair $i starts at baseline (-100 dB)" || bad "pair $i starts degraded: $(noise_db) dB"
    # SINR recovers ~5 s after noise off but the filtered value needs ~15 s to settle; a 1 s gap
    # produced "baseline" snapshots still at 13 dB (measured 2026-11-18).
    sleep "$BSETTLE"
    noise_is -100.0 || bad "pair $i left the baseline during settle: $(noise_db) dB"
    python3 "$EVAL" snap "$OUT/rep$i-a.json"
    v=$(relay_noise moderate 2>/dev/null); [ -n "$v" ] || v=$(setnoise "$DEG_DB" 2>/dev/null)
    [ "$v" = "$DEG_DB" ] && ok "rep $i noise set to $v dB (relay verified)" || bad "rep $i noise read back '$v'"
    sleep "$SETTLE"
    python3 "$EVAL" snap "$OUT/rep$i-b.json"
    if [ $((i % 2)) = 0 ]; then
      python3 "$EVAL" prompt "$OUT/rep$i-b.json" "$OUT/rep$i-a.json" "$OUT/rep$i-prompt.txt"
    else
      python3 "$EVAL" prompt "$OUT/rep$i-a.json" "$OUT/rep$i-b.json" "$OUT/rep$i-prompt.txt"
    fi
    echo "  info  prompt $(wc -c < "$OUT/rep$i-prompt.txt") bytes"
    if ! llm_ok; then
      echo "  warn  edge model not answering; waiting up to 120 s"
      llm_wait 120 || bad "rep $i edge model did not recover before the request"
    fi
    ask "$OUT/rep$i-prompt.txt" "$OUT/rep$i-answer.json"
    grade_rep "$i" "$OUT/rep$i-a.json" "$OUT/rep$i-b.json" "$OUT/rep$i-answer.json" > "$OUT/rep$i-grade.txt"
    cat "$OUT/rep$i-grade.txt" | tee -a "$OUT/summary.txt"
    c1=$((c1+C1)); c2=$((c2+C2)); c3=$((c3+C3)); c4=$((c4+C4))
    restore
  done
  echo "== Summary" | tee -a "$OUT/summary.txt"
  [ "$c1" -ge 2 ] && ok "C1 diagnosis $c1/$REPS (need >= 2)" || bad "C1 diagnosis $c1/$REPS (need >= 2)"
  [ "$c2" -ge 2 ] && ok "C2 action     $c2/$REPS (need >= 2)" || bad "C2 action     $c2/$REPS (need >= 2)"
  [ "$c3" -ge "$REPS" ] && ok "C3 latency    $c3/$REPS within 120 s" || bad "C3 latency    $c3/$REPS within 120 s"
  [ "$c4" -ge "$REPS" ] && ok "C4 grounding  $c4/$REPS without fabricated numbers" || bad "C4 grounding  $c4/$REPS without fabricated numbers"
  echo "  info  results: $OUT"
  if [ $F = 0 ]; then echo "GATE D3 run: PASS" | tee -a "$OUT/summary.txt"; return 0
  else echo "GATE D3 run: FAIL ($F)" | tee -a "$OUT/summary.txt"; return 1; fi
}

latest(){ ls -1dt "$REPO"/docs/experiments/data/bench-d3-* 2>/dev/null | head -1; }

case "$MODE" in
  preview) pre; [ $F = 0 ] && warm; echo "== $([ $F = 0 ] && echo 'preview OK' || echo "preview FAIL ($F)")" ;;
  run) run; exit $? ;;
  restore) restore ;;
  check)
    D=$(latest); [ -n "$D" ] || { echo "  FAIL  no bench-d3-* results"; exit 1; }
    echo "== Check $D"
    grep -q "GATE D3 run: PASS" "$D/summary.txt" 2>/dev/null && ok "summary records GATE D3 run: PASS" \
      || bad "no PASS gate in $D/summary.txt"
    n=$(ls "$D"/rep*-answer.json 2>/dev/null | wc -l)
    [ "$n" -ge 3 ] && ok "$n answers recorded" || bad "only $n answers recorded"
    echo "== $([ $F = 0 ] && echo 'check OK' || echo "check FAIL ($F)")" ;;
  *) echo "unknown MODE=$MODE (preview|run|restore|check)"; exit 2 ;;
esac
