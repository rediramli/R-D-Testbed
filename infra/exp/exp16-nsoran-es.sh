#!/usr/bin/env bash
# Experiment 16: one closed-loop run of the Orange energy-saving xApp against the ns-O-RAN simulator.
# Runs on the GPU PC (vigneshPC, 10.42.0.92) under ~/ric-taap, not on the bench. No sudo, no GPU.
# Starts nearRT-RIC, the ns-3 scenario and xapp_es_with_cell_util at nice 10, waits, then stops all three by PID.
#
#   scp infra/exp/exp16-nsoran-es.sh fssd@10.42.0.92:ric-taap/run/
#   ssh fssd@10.42.0.92 'SIM=20 WALL=300 bash ric-taap/run/exp16-nsoran-es.sh'
#
# SIM   simulated seconds (default 20)        WALL  wall-clock limit in seconds (default 300)
# INDP  E2 indication period in seconds, 0.01-2 (default 0.1; larger runs faster)
# Logs: ~/ric-taap/run/log/<UTC time>/{ric,ns3,xapp}.log; PASS needs a handover and a switch-off, both ACKed.
set -u
B=${RIC_TAAP:-$HOME/ric-taap}
R=$B/run; F=$B/flexric/build; N=$B/ns-O-RAN-flexric/mmwave-LENA-oran
SIM=${SIM:-20}; WALL=${WALL:-300}; INDP=${INDP:-0.1}
L=$R/log/$(date -u +%Y%m%dT%H%M%SZ); mkdir -p "$L"
SCEN=$N/build/scratch/ns3.42-Energy_saving_with_cell_utilization_scenario-optimized
export LD_LIBRARY_PATH=$B/prefix/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}

# anchored to the program path, so a shell whose command line merely mentions the name does not match
for p in '^\./nearRT-RIC' '^\./xapp_es_with_cell_util' '^[^ ]*/ns3\.42-Energy_saving_with_cell_utilization'; do
  if pgrep -u "$USER" -f "$p" >/dev/null; then echo "FAIL: $p already running; stop it first"; exit 1; fi
done

PIDS=()
cleanup() {
  for p in "${PIDS[@]}"; do kill "$p" 2>/dev/null; done
  sleep 2
  for p in "${PIDS[@]}"; do kill -9 "$p" 2>/dev/null; done
}
trap cleanup EXIT INT TERM

(cd "$F/examples/ric" && exec nice -n 10 ./nearRT-RIC -c "$R/flexric.conf" -p "$R/sm/") >"$L/ric.log" 2>&1 &
PIDS+=($!); sleep 2
(cd "$N" && exec nice -n 10 "$SCEN" --simTime="$SIM" --indicationPeriodicity="$INDP" --e2TermIp=127.0.0.1) >"$L/ns3.log" 2>&1 &
NS=$!; PIDS+=($NS); sleep 8
(cd "$F/examples/xApp/c/orange" && exec nice -n 10 ./xapp_es_with_cell_util -c "$R/flexric.conf" -p "$R/sm/") >"$L/xapp.log" 2>&1 &
PIDS+=($!)

t=0
while kill -0 "$NS" 2>/dev/null && [ "$t" -lt "$WALL" ]; do sleep 5; t=$((t + 5)); done
state=finished; kill -0 "$NS" 2>/dev/null && state="stopped at WALL=${WALL}s"
cleanup; trap - EXIT

e2=$(grep -c "E2 SETUP-REQUEST rx" "$L/ric.log")
sub=$(grep -c "Successfully subscribed" "$L/xapp.log")
ho=$(grep -c "Send Handover Control" "$L/xapp.log")
off=$(grep -c "Send switch off Control" "$L/xapp.log")
ack=$(grep -c "CONTROL ACKNOWLEDGE rx" "$L/ric.log")
echo "log $L  wall ${t}s  ns-3 $state"
echo "E2 setup $e2  KPM subscriptions $sub  handover $ho  switch-off $off  control ACK $ack"
if [ "$e2" -ge 1 ] && [ "$sub" -eq "$e2" ] && [ "$ho" -ge 1 ] && [ "$off" -ge 1 ] && [ "$ack" -ge 2 ]; then
  echo PASS; exit 0
fi
echo "FAIL (no full KPM -> handover -> switch-off loop in this run)"; exit 1
