#!/usr/bin/env bash
# Experiment 16: one closed-loop run of the Orange energy-saving xApp against the ns-O-RAN simulator.
# Runs on the GPU PC (vigneshPC, 10.42.0.92) under ~/ric-taap, not on the bench. No sudo, no GPU.
# Starts nearRT-RIC, the ns-3 scenario and xapp_es_with_cell_util at nice 10, waits, then stops all three by PID.
# The dashboard starts it through sim-relay.py (infra/dash/sim.sh); by hand:
#
#   scp infra/exp/exp16-nsoran-es.sh fssd@10.42.0.92:ric-taap/run/
#   ssh fssd@10.42.0.92 'SIM=20 WALL=300 bash ric-taap/run/exp16-nsoran-es.sh'
#
# SIM   simulated seconds (default 20)        WALL  wall-clock limit in seconds (default 300)
# INDP  E2 indication period in seconds, 0.01-2 (default 0.1; larger runs faster)
# PRESET  name recorded in run.json (default manual)
# Each run gets its own directory ~/ric-taap/run/log/<UTC time>/: ric.log, xapp.log, ns3.log, the ns-3 traces
# (ns-3 runs there), and run.json (preset, times, state, counts). The large per-packet traces the dashboard does not
# read are deleted after the run unless KEEP_TRACES=1. Only the newest KEEP runs (default 20) are kept.
# Output is line-buffered (stdbuf) so the relay sees each xApp decision when it is printed.
# PASS needs every E2 node subscribed and a handover and a switch-off, both ACKed.
set -u
B=${RIC_TAAP:-$HOME/ric-taap}
R=$B/run; F=$B/flexric/build; N=$B/ns-O-RAN-flexric/mmwave-LENA-oran
SIM=${SIM:-20}; WALL=${WALL:-300}; INDP=${INDP:-0.1}; PRESET=${PRESET:-manual}; KEEP=${KEEP:-20}
ID=$(date -u +%Y%m%dT%H%M%SZ); L=$R/log/$ID; mkdir -p "$L"
SCEN=$N/build/scratch/ns3.42-Energy_saving_with_cell_utilization_scenario-optimized
export LD_LIBRARY_PATH=$B/prefix/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
T0=$(date +%s)

meta() {  # state [extra json fields]
  printf '{"id":"%s","preset":"%s","simTime":%s,"indicationPeriodicity":%s,"wallLimit":%s,"started":%s,"state":"%s"%s}\n' \
    "$ID" "$PRESET" "$SIM" "$INDP" "$WALL" "$T0" "$1" "${2:-}" > "$L/run.json.tmp" && mv "$L/run.json.tmp" "$L/run.json"
}

# anchored to the program path, so a shell whose command line merely mentions the name does not match
for p in '^\./nearRT-RIC' '^\./xapp_es_with_cell_util' '^[^ ]*/ns3\.42-Energy_saving_with_cell_utilization'; do
  if pgrep -u "$USER" -f "$p" >/dev/null; then meta failed ',"error":"another run is active"'; echo "FAIL: $p already running; stop it first"; exit 1; fi
done

PIDS=()
cleanup() {
  for p in "${PIDS[@]}"; do kill "$p" 2>/dev/null; done
  sleep 2
  for p in "${PIDS[@]}"; do kill -9 "$p" 2>/dev/null; done
}
trap 'cleanup; meta stopped ",\"ended\":$(date +%s)"; exit 1' INT TERM
trap cleanup EXIT
meta starting

(cd "$F/examples/ric" && exec stdbuf -oL -eL nice -n 10 ./nearRT-RIC -c "$R/flexric.conf" -p "$R/sm/") >"$L/ric.log" 2>&1 &
PIDS+=($!); sleep 2
(cd "$L" && exec stdbuf -oL -eL nice -n 10 "$SCEN" --simTime="$SIM" --indicationPeriodicity="$INDP" --e2TermIp=127.0.0.1) >"$L/ns3.log" 2>&1 &
NS=$!; PIDS+=($NS); sleep 8
(cd "$F/examples/xApp/c/orange" && exec stdbuf -oL -eL nice -n 10 ./xapp_es_with_cell_util -c "$R/flexric.conf" -p "$R/sm/") >"$L/xapp.log" 2>&1 &
PIDS+=($!)
meta running ",\"pid\":$$"

t=0
while kill -0 "$NS" 2>/dev/null && [ "$t" -lt "$WALL" ]; do sleep 5 & wait $!; t=$((t + 5)); done   # wait: a stop (TERM) acts at once
end=finished; kill -0 "$NS" 2>/dev/null && end=wall-limit
cleanup; trap - EXIT INT TERM

[ "${KEEP_TRACES:-0}" = 1 ] || rm -f "$L"/{RxPacketTrace,DlPhyTransmissionTrace,EnbSchedAllocTraces,X2Stats,MmWaveSinrTime,RlcAmBufferSize}.txt

e2=$(grep -c "E2 SETUP-REQUEST rx" "$L/ric.log")
sub=$(grep -c "Successfully subscribed" "$L/xapp.log")
ho=$(grep -c "Send Handover Control" "$L/xapp.log")
off=$(grep -c "Send switch off Control" "$L/xapp.log")
ack=$(grep -c "CONTROL ACKNOWLEDGE rx" "$L/ric.log")
res=FAIL
[ "$e2" -ge 1 ] && [ "$sub" -eq "$e2" ] && [ "$ho" -ge 1 ] && [ "$off" -ge 1 ] && [ "$ack" -ge 2 ] && res=PASS
meta done ",\"ended\":$(date +%s),\"end\":\"$end\",\"result\":\"$res\",\"e2Setup\":$e2,\"subscriptions\":$sub,\"handovers\":$ho,\"switchOffs\":$off,\"controlAcks\":$ack"

# keep the newest $KEEP run directories (only ours: names are UTC timestamps)
ls -1d "$R"/log/20[0-9][0-9][01][0-9][0-3][0-9]T[0-9][0-9][0-9][0-9][0-9][0-9]Z 2>/dev/null | head -n -"$KEEP" | xargs -r rm -rf

echo "log $L  wall ${t}s  ns-3 $end"
echo "E2 setup $e2  KPM subscriptions $sub  handover $ho  switch-off $off  control ACK $ack"
echo "$res"; [ "$res" = PASS ]
