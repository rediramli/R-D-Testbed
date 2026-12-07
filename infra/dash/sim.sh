#!/usr/bin/env bash
# Experiment 16: the sim relay on the GPU PC (vigneshPC), so the dashboard's "Simulated RAN" page can start runs of
# ns-O-RAN + FlexRIC and show cells, UEs, KPIs and the xApp's decisions. Needs the build of EXP-16 in ~/ric-taap there.
# Run ON REDLAB from the repo root as the login user (no sudo):   MODE=preview bash infra/dash/sim.sh
#   MODE=preview  preconditions; changes nothing
#   MODE=apply    copy sim-relay.py and exp16-nsoran-es.sh to ~/ric-taap/run/, create the relay token there if missing
#                 (mode 600), (re)start the relay as a user process (nice 10), copy the token into the core Secret
#                 fct-dash-sim, restart the dashboard, then check. The page itself comes with dash.sh (app.py, index.html,
#                 the Secret mount): sudo MODE=apply bash infra/dash/dash.sh
#   MODE=check    relay on 10.42.0.92:8095 only, reachable from the core host, start/stop refused without the token,
#                 dashboard sees it
#   MODE=remove   stop the relay, delete its token and the core Secret (run directories and logs stay)
# The relay does not survive a reboot of the GPU PC: MODE=apply again. No sudo, no GPU, nothing outside ~/ric-taap.
set -u
MODE=${MODE:-preview}
DIR=$(cd "$(dirname "$0")" && pwd); REPO=$(cd "$DIR/../.." && pwd)
GPU=${SIM_HOST:-fssd@10.42.0.92}; IP=10.42.0.92; PORT=8095; RELAY=http://$IP:$PORT; URL=http://10.42.0.2:30880
R='~/ric-taap/run'
gpu(){ ssh -o BatchMode=yes -o ConnectTimeout=5 "$GPU" "$@"; }
tiny(){ ssh -o BatchMode=yes -o ConnectTimeout=5 tiny "$@"; }
F=0; ok(){ echo "  PASS  $1"; }; bad(){ echo "  FAIL  $1"; F=$((F+1)); }

pre(){
  echo "== Preconditions"
  for f in "$REPO/sim-relay.py" "$REPO/infra/exp/exp16-nsoran-es.sh"; do [ -f "$f" ] && ok "${f#$REPO/} ($(sha256sum "$f" | cut -c1-16))" || bad "missing $f"; done
  gpu true 2>/dev/null && ok "ssh $GPU" || { bad "cannot ssh $GPU (key login)"; return; }
  gpu "test -x ~/ric-taap/flexric/build/examples/ric/nearRT-RIC && test -x ~/ric-taap/ns-O-RAN-flexric/mmwave-LENA-oran/build/scratch/ns3.42-Energy_saving_with_cell_utilization_scenario-optimized && test -d $R/sm" \
    && ok "EXP-16 build present in ~/ric-taap" || bad "EXP-16 build missing on the GPU PC (docs/experiments/EXP-16-nsoran-sim.md)"
  l=$(gpu "ss -Hltn '( sport = :$PORT )'" 2>/dev/null)
  if [ -z "$l" ]; then ok "port $PORT free on the GPU PC"
  elif gpu "pgrep -u \$USER -f '^python3 .*sim-relay.py'" >/dev/null 2>&1; then ok "port $PORT held by our sim relay (re-apply)"
  else bad "port $PORT in use on the GPU PC: $l"; fi
  tiny "ping -c1 -W2 $IP >/dev/null" && ok "core host reaches $IP" || bad "core host cannot reach $IP"
  echo "  info  free disk on the GPU PC: $(gpu "df -h ~ | awk 'NR==2{print \$4}'" 2>/dev/null); each run keeps about 20 MB, the newest 20 runs are kept (about 400 MB)"
}

check(){
  echo "== Checks"
  [ "$(tiny "curl -s -m 3 $RELAY/healthz")" = ok ] && ok "relay answers on $RELAY (from the core host)" || bad "relay not answering on $RELAY"
  c=$(gpu "curl -s -m 3 -o /dev/null -w '%{http_code}' $RELAY/healthz")
  [ "$c" = 403 ] && ok "a client outside the allow list is refused (403, from the GPU PC's own LAN address)" || bad "client outside the allow list got HTTP $c"
  ls=$(gpu "ss -Hltn '( sport = :$PORT )'" | awk '{print $4}' | tr '\n' ' ')
  [ "$ls" = "$IP:$PORT " ] && ok "listens on $IP:$PORT only" || bad "listeners on port $PORT: '$ls'"
  r=$(tiny "curl -s -m 5 $RELAY/sim/status")
  echo "$r" | grep -q '"presets"' && ok "core host reads the relay status" \
    || bad "core host cannot read the relay ('${r:0:80}'); a firewall on the GPU PC? (sudo ufw allow from 10.42.0.2 to any port $PORT proto tcp)"
  c=$(tiny "curl -s -m 5 -o /dev/null -w '%{http_code}' -X POST $RELAY/sim/start --data-binary '{\"preset\":\"es-5s\"}'")
  [ "$c" = 401 ] && ok "start without token refused (401)" || bad "start without token got HTTP $c"
  c=$(tiny "curl -s -m 5 -o /dev/null -w '%{http_code}' -X POST $RELAY/sim/stop -H 'X-Relay-Token: wrong-$RANDOM'")
  [ "$c" = 401 ] && ok "stop with a wrong token refused (401)" || bad "stop with a wrong token got HTTP $c"
  c=$(curl -s -m 5 -o /dev/null -w '%{http_code}' $RELAY/sim/status)
  [ "$c" = 200 ] && echo "  info  REDLAB may read the relay too (RELAY_ALLOW)" || echo "  info  REDLAB read: HTTP $c"
  st=$(curl -s -m 8 $URL/api/sim/status)
  echo "$st" | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d.get("available") else 1)' 2>/dev/null \
    && ok "dashboard sees the relay (/api/sim/status)" \
    || bad "dashboard sim status: ${st:0:160} (after sim.sh apply: sudo MODE=apply bash infra/dash/dash.sh for the page and the Secret mount)"
  echo "RESULT: $([ $F = 0 ] && echo PASS || echo "FAIL ($F)")"
}

start_relay(){
  gpu "cd ~/ric-taap/run && { [ -f sim-relay.pid ] && kill \$(cat sim-relay.pid) 2>/dev/null; sleep 1; }; \
       RELAY_BIND=$IP RELAY_PORT=$PORT setsid nohup nice -n 10 python3 -I sim-relay.py >> sim-relay.log 2>&1 < /dev/null & echo \$! > sim-relay.pid; sleep 2; tail -2 sim-relay.log"
}

case "$MODE" in
preview)
  pre
  echo "== Would do"
  echo "  GPU PC: copy sim-relay.py and exp16-nsoran-es.sh to ~/ric-taap/run/, token ~/ric-taap/run/relay.token (random, if missing; not shown),"
  echo "          start the relay on $IP:$PORT (user process, nice 10)"
  echo "  core: Secret fct-dash-sim (copy of the token), restart fct-dash"
  echo "  then: sudo MODE=apply bash infra/dash/dash.sh (page, Secret mount); undo: MODE=remove bash infra/dash/sim.sh" ;;
apply)
  pre
  [ $F = 0 ] || { echo "STOP: preconditions failed"; exit 1; }
  scp -q "$REPO/sim-relay.py" "$REPO/infra/exp/exp16-nsoran-es.sh" "$GPU:ric-taap/run/"
  gpu "cd ~/ric-taap/run && if [ ! -s relay.token ]; then umask 077; head -c 32 /dev/urandom | base64 | tr -d '/+=\n' > relay.token; echo 'relay token created (not shown)'; fi; chmod 600 relay.token"
  start_relay
  gpu "cat ~/ric-taap/run/relay.token" \
    | tiny 'umask 077; t=$(mktemp); cat > $t; k3s kubectl -n fct-dash create secret generic fct-dash-sim --from-file=token=$t --dry-run=client -o yaml | k3s kubectl apply -f -; rm -f $t' >/dev/null \
    && echo "secret/fct-dash-sim applied on the core (not shown)"
  tiny 'k3s kubectl -n fct-dash rollout restart deploy/fct-dash && k3s kubectl -n fct-dash rollout status deploy/fct-dash --timeout=120s'
  sleep 8; F=0; check ;;
check) check ;;
remove)
  gpu "cd ~/ric-taap/run && { [ -f sim-relay.pid ] && kill \$(cat sim-relay.pid) 2>/dev/null; rm -f sim-relay.pid relay.token; }"
  tiny 'k3s kubectl -n fct-dash delete secret fct-dash-sim --ignore-not-found; k3s kubectl -n fct-dash rollout restart deploy/fct-dash' ;;
*) echo "MODE must be preview, apply, check or remove"; exit 1 ;;
esac
