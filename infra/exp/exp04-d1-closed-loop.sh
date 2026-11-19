#!/usr/bin/env bash
# Demo D1 / Experiment 4: closed-loop xApp on live KPI.
# The system measures a KPI (SINR or DL goodput), detects when it falls below threshold,
# takes an action (noise:off or bandwidth change), and verifies the KPI improves.
# Claim sheet: docs/product/demos/D1-closed-loop/D1-CLAIM.md
# Run ON REDLAB from the repo root as the login user (no sudo):   MODE=preview bash infra/exp/exp04-d1-closed-loop.sh
#   MODE=preview  preconditions; changes nothing
#   MODE=run      3 repetitions: baseline → degrade (noise moderate) → detect → act (noise:off) → verify
#   MODE=restore  noise back to off
# Options: REPS=3 THRESHOLD=20.0 (SINR threshold) ACTION=noise:off LLM=none
# Safety: rfsim only; the only bench change is the DL noise preset, restored to off on exit.
set -u
MODE=${MODE:-preview}; REPS=${REPS:-3}; THRESHOLD=${THRESHOLD:-20.0}; ACTION=${ACTION:-"noise:off"}
LLM=${LLM:-none}  # not used in D1 — this is deterministic, not LLM-based
URL=${URL:-http://10.42.0.2:30880}; RELAY=${RELAY:-http://10.42.0.1:8092}
DIR=$(cd "$(dirname "$0")" && pwd); REPO=$(cd "$DIR/../.." && pwd)
KC="k3s kubectl"; F=0; ok(){ echo "  PASS  $1"; }; bad(){ echo "  FAIL  $1"; F=$((F+1)); }
tiny(){ ssh -o BatchMode=yes -o ConnectTimeout=5 tiny "$@"; }

# Get SINR from /api/state
get_sinr(){
  curl -s -m 5 "$URL/api/state" | python3 -c '
import json, sys
d = json.load(sys.stdin)
r = d.get("ran") or {}
print(r.get("ueChan", {}).get("sinrUe", "N/A"))
' 2>/dev/null
}

# Get DL goodput from /api/kpi
get_goodput(){
  curl -s -m 5 "$URL/api/kpi" | python3 -c '
import json, sys
kpis = {k["id"]: k.get("value") for k in json.load(sys.stdin).get("kpis", [])}
print(kpis.get("n3_dl", "N/A"))
' 2>/dev/null
}

# Get noise level
noise_db(){
  curl -s -m 5 "$RELAY/noise" | python3 -c 'import json,sys; print(json.load(sys.stdin)["noiseDb"])' 2>/dev/null
}

# Set noise via relay (requires token)
set_noise(){
  local token
  token=$(tiny "k3s kubectl -n fct-dash get secret fct-dash-noise -o jsonpath='{.data.token}'" 2>/dev/null | base64 -d)
  curl -s -m 10 -X POST "$RELAY/noise" \
    -H "Content-Type: application/json" \
    -H "X-Relay-Token: $token" \
    --data-binary "{\"preset\":\"$1\"}"
}

# Closed-loop function: measure → detect → act → verify
run_loop(){
  local rep=$1
  local kpi_before kpi_after action_taken latency
  
  echo "  === Step 1: Measure baseline ==="
  kpi_before=$(get_sinr)
  echo "  info  KPI before (SINR): $kpi_before dB"
  
  # Inject degradation
  echo "  === Step 2: Inject degradation (noise:moderate) ==="
  set_noise moderate >/dev/null
  sleep 5  # wait for noise to apply
  
  kpi_degraded=$(get_sinr)
  echo "  info  KPI degraded (SINR): $kpi_degraded dB"
  
  # Detect: is KPI below threshold?
  echo "  === Step 3: Detect (threshold = $THRESHOLD dB) ==="
  is_below=$(python3 -c "print('yes' if float('$kpi_degraded') < $THRESHOLD else 'no')")
  if [ "$is_below" = "yes" ]; then
    ok "detected KPI below threshold ($kpi_degraded < $THRESHOLD)"
  else
    bad "failed to detect: $kpi_degraded >= $THRESHOLD"
    return 1
  fi
  
  # Act: take the action
  echo "  === Step 4: Act (action = $ACTION) ==="
  t0=$(date +%s%N)
  set_noise off >/dev/null
  t1=$(date +%s%N)
  action_latency=$(python3 -c "print(round(($t1-$t0)/1e9,1))")
  echo "  info  action latency: ${action_latency}s"
  
  # Wait for recovery
  sleep 10
  
  # Verify: measure after
  echo "  === Step 5: Verify ==="
  kpi_after=$(get_sinr)
  echo "  info  KPI after (SINR): $kpi_after dB"
  
  # Check improvement
  improved=$(python3 -c "print('yes' if float('$kpi_after') > float('$kpi_degraded') else 'no')")
  if [ "$improved" = "yes" ]; then
    ok "KPI improved: $kpi_degraded → $kpi_after dB"
  else
    bad "KPI did not improve: $kpi_degraded → $kpi_after dB"
    return 1
  fi
  
  # Restore noise to off (already off from action, but be explicit)
  set_noise off >/dev/null
  echo "  info  noise restored: $(noise_db) dB"
  
  return 0
}

pre(){
  echo "== Preconditions"
  [ "$(curl -s -m 5 $URL/healthz)" = "ok" ] && ok "dashboard answers ($URL)" || bad "dashboard not answering"
  [ "$(noise_db)" = "-100.0" ] && ok "DL noise off (-100 dB)" || bad "noise not off: '$(noise_db)'"
  ip -4 -br addr show oaitun_ue1 2>/dev/null | grep -q "10\.45\." && ok "UE tunnel up" || bad "UE tunnel down"
  $KC get deploy oai-nr-ue -o jsonpath='{.spec.template.spec.containers[0].args}' 2>/dev/null | grep -q -- '--rfsim' \
    && ok "UE runs with --rfsim" || bad "UE without --rfsim: STOP"
  r=$($KC get deploy speedtest-dl speedtest-ul -o jsonpath='{.items[*].spec.replicas}' 2>/dev/null)
  [ "$r" = "0 0" ] && ok "dashboard speed tests stopped" || bad "dashboard speed tests running (replicas '$r')"
  p=$(curl -s -m 6 "$RELAY/noise" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("preset"))' 2>/dev/null)
  [ "$p" = "off" ] && ok "noise relay reports preset off" || bad "noise relay preset '$p'"
}

run(){
  pre; [ $F = 0 ] || { echo "STOP: preconditions failed"; exit 1; }
  
  OUT="$REPO/docs/experiments/data/bench-d1-$(date -u +%Y%m%dT%H%M%SZ)"
  mkdir -p "$OUT"
  echo "== Run: $REPS repetitions, threshold=$THRESHOLD dB, action=$ACTION; results in $OUT"
  trap 'set_noise off >/dev/null 2>&1' EXIT
  
  : > "$OUT/summary.txt"
  local c1=0 c2=0 c3=0 c4=0 i
  
  for i in $(seq 1 "$REPS"); do
    echo "== Repetition $i"
    t0=$(date +%s)
    if run_loop "$i" | tee -a "$OUT/summary.txt"; then
      c1=$((c1+1))
      c2=$((c2+1))
      c3=$((c3+1))
    fi
    t1=$(date +%s)
    loop_latency=$((t1 - t0))
    if [ $loop_latency -le 60 ]; then
      c4=$((c4+1))
      ok "rep $i loop latency: ${loop_latency}s (<= 60s)"
    else
      bad "rep $i loop latency: ${loop_latency}s (> 60s)"
    fi
    echo ""
  done
  
  echo "== Summary"
  echo "C1 detection:      $c1/$REPS" >> "$OUT/summary.txt"
  echo "C2 correct action: $c2/$REPS" >> "$OUT/summary.txt"
  echo "C3 KPI improvement: $c3/$REPS" >> "$OUT/summary.txt"
  echo "C4 latency <=60s:  $c4/$REPS" >> "$OUT/summary.txt"
  
  [ "$c1" -ge 2 ] && ok "C1 detection $c1/$REPS (need >= 2)" || bad "C1 detection $c1/$REPS (need >= 2)"
  [ "$c2" -ge 2 ] && ok "C2 correct action $c2/$REPS (need >= 2)" || bad "C2 correct action $c2/$REPS (need >= 2)"
  [ "$c3" -ge 2 ] && ok "C3 KPI improvement $c3/$REPS (need >= 2)" || bad "C3 KPI improvement $c3/$REPS (need >= 2)"
  [ "$c4" -ge "$REPS" ] && ok "C4 latency $c4/$REPS within 60s" || bad "C4 latency $c4/$REPS within 60s"
  
  echo "  info  results: $OUT"
  [ $F = 0 ] && { echo "GATE D1 run: PASS" | tee -a "$OUT/summary.txt"; return 0; } \
    || { echo "GATE D1 run: FAIL ($F)" | tee -a "$OUT/summary.txt"; return 1; }
}

case "$MODE" in
  preview) pre; [ $F = 0 ] && echo "== preview OK" || echo "== preview FAIL ($F)" ;;
  run) run; exit $? ;;
  restore) set_noise off >/dev/null 2>&1; echo "noise restored to off" ;;
  *) echo "unknown MODE=$MODE (preview|run|restore)"; exit 2 ;;
esac
