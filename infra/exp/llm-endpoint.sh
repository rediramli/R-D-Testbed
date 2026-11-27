#!/usr/bin/env bash
# Resolve the TelecomGPT backend. Prints two lines on stdout:
#   line 1: base URL (no trailing slash)
#   line 2: model id
# Order:
#   1. LLM / MODEL from the environment (explicit override, MODEL optional)
#   2. known hosts: 10.42.0.153:8080 (llama.cpp, original) and 10.42.0.92:8080 (DHCP after a reboot)
#   3. Jetson Ollama at 10.42.0.3:11434 (telecomgpt-r1:q3_k_m)
#   4. last resort: scan the bench LAN 10.42.0.0/24 for a host that answers /v1/models on 8080
# Exit 0 when a backend answered, 1 when nothing did (prints the preferred host anyway).
# Usage: { read -r LLM; read -r MODEL; } < <(bash infra/exp/llm-endpoint.sh)
set -u

have(){ [ "$(curl -s -m "${2:-4}" -o /dev/null -w '%{http_code}' "$1/v1/models" 2>/dev/null)" = 200 ]; }
model_at(){
  curl -s -m 5 "$1/v1/models" 2>/dev/null | python3 -c \
    'import json,sys;d=json.load(sys.stdin);ids=[m.get("id") for m in d.get("data",[]) if m.get("id")];print(ids[0] if ids else "")' 2>/dev/null
}
emit(){ echo "$1"; echo "${2:-$(model_at "$1")}"; exit 0; }

if [ -n "${LLM:-}" ]; then
  M=${MODEL:-$(model_at "$LLM")}
  echo "$LLM"; echo "${M:-TelecomGPT-R1 Q4_K_M}"; exit 0
fi

for ip in 10.42.0.153 10.42.0.92; do
  have "http://$ip:8080" && emit "http://$ip:8080"
done

have "http://10.42.0.3:11434" 6 && emit "http://10.42.0.3:11434" "telecomgpt-r1:q3_k_m"

if command -v nmap >/dev/null 2>&1; then
  while read -r ip; do
    [ -n "$ip" ] && have "http://$ip:8080" && emit "http://$ip:8080"
  done < <(nmap -p 8080 -n -T4 --open 10.42.0.0/24 2>/dev/null \
             | awk '/Nmap scan report/{h=$NF} /8080\/tcp open/{print h}')
fi

echo "http://10.42.0.153:8080"; echo "TelecomGPT-R1 Q4_K_M"; exit 1
