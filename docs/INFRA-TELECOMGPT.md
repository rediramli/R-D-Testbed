# TelecomGPT Inference Server

**Date**: 2026-11-23 (updated 2026-11-27)  
**Status**: ✅ Online on vigneshPC — DHCP address changed to `10.42.0.92`

## Backends

| Role | Host | Port | Runtime | Model | Status |
|------|------|------|---------|-------|--------|
| Primary | 10.42.0.92 (`vigneshPC`) | 8080 | llama.cpp | TelecomGPT-R1 Q4_K_M | ✅ up (was `10.42.0.153` until 2026-11-27) |
| Fallback | 10.42.0.3 (Jetson Orin NX) | 11434 | Ollama | telecomgpt-r1:q3_k_m | ✅ up (13.3 GB, listens on `*:11434`) |

### The address moves after a reboot
`vigneshPC` is a DHCP client of REDLAB's shared-mode dnsmasq (`10.42.0.10–254`, 1 h lease). After a restart it can
come back on a different address: on 2026-11-21 it was `10.42.0.153`, on 2026-11-27 it was `10.42.0.92`. That is why
OpenCode lost the provider: its `baseURL` still pointed at the old IP.

Find the current address and name:

```bash
journalctl --since "-3 days" | grep "DHCPACK(enp128s31f6)" | tail
# -> DHCPACK(enp128s31f6) 10.42.0.92 9c:69:d3:bf:5b:08 vigneshPC
nslookup vigneshpc 10.42.0.1      # dnsmasq resolves the lease name
```

### Make the address stable (one-time, needs sudo)

Reserve the address for the machine's MAC (currently `9c:69:d3:bf:5b:08`):

```bash
sudo mkdir -p /etc/NetworkManager/dnsmasq-shared.d
echo 'dhcp-host=9c:69:d3:bf:5b:08,vigneshpc,10.42.0.92' | \
  sudo tee /etc/NetworkManager/dnsmasq-shared.d/vigneshpc.conf
sudo systemctl reload NetworkManager     # or: nmcli connection down/up "Wired connection 1"
```

dnsmasq runs with `--conf-dir=/etc/NetworkManager/dnsmasq-shared.d`, so the file is picked up on the next reload.
Keep the address in the file equal to the one in the OpenCode config and in `infra/exp/llm-endpoint.sh`.

## OpenCode provider

`~/.config/opencode/opencode.jsonc` defines the provider:

```jsonc
"telecomgpt": {
  "package": "@opencode/ai/providers/openai-compatible",
  "settings": { "baseURL": "http://10.42.0.92:8080/v1", "headerTimeout": 300000 },
  "body": { "chat_template_kwargs": { "enable_thinking": false } },
  "models": { "r1": { "modelID": "KU-DFI/TelecomGPT-R1", "name": "TelecomGPT-R1 Q8_0" } }
}
```

Update `baseURL` whenever the DHCP address changes, then restart the OpenCode session.

## Automatic backend selection

`infra/exp/exp03-llm-edge.sh` does not hardcode one host. It calls `infra/exp/llm-endpoint.sh`, which resolves the
backend in this order:

1. `LLM`/`MODEL` from the environment, when set;
2. known llama.cpp hosts `10.42.0.153:8080` and `10.42.0.92:8080`;
3. Jetson Ollama `10.42.0.3:11434` (`telecomgpt-r1:q3_k_m`);
4. a `nmap` scan of `10.42.0.0/24` for any host that answers `/v1/models` on 8080.

```bash
bash infra/exp/llm-endpoint.sh     # line 1: base URL, line 2: model id
```

Override explicitly when needed:

```bash
LLM=http://10.42.0.3:11434 MODEL=telecomgpt-r1:q3_k_m MODE=run bash infra/exp/exp03-llm-edge.sh
```

## API (both runtimes, OpenAI-compatible)

### List models
```bash
GET  http://<host>:<port>/v1/models
```

### Chat completion
```bash
POST http://<host>:<port>/v1/chat/completions
Content-Type: application/json

{
  "model": "telecomgpt-r1:q3_k_m",
  "messages": [{"role": "user", "content": "..."}],
  "max_tokens": 50,
  "temperature": 0.7
}
```

Both llama.cpp and Ollama answer this schema, so the D3 script and grader work unchanged.
Ollama additionally offers its native API at `/api/generate` and `/api/version`.

## Measured performance (2026-11-25, Jetson Orin NX Q3_K_M)

| Test | Result |
|------|--------|
| 40 generated tokens via `/api/generate` | 11.4 s eval (~3.5 tok/s), 30 s wall |
| 50 tokens via `/v1/chat/completions`, JSON-only answer | 15 s, `finish_reason=stop`, output `{"ok":true}` |

The Jetson is usable for batch/async D3 runs but slower than the offline llama.cpp host. With `MAXTOK=600` a D3 answer can
exceed the 120 s C3 latency limit; keep `MAXTOK` low (150–250) when running on the fallback.

## Primary host details (vigneshPC, 10.42.0.92)

| Attribute | Value |
|-----------|-------|
| Model | TelecomGPT-R1 Q4_K_M |
| Format | GGUF (Q4_K - Medium) |
| Parameters | ~26.9B |
| File size | ~16.7 GB |
| Context | 131,072 tokens |
| Vocab | 248,320 tokens |
| Embedding dim | 5,120 |

## Integration example

```python
def call_telecomgpt(prompt, max_tokens=200, temperature=0.1,
                    base="http://10.42.0.3:11434", model="telecomgpt-r1:q3_k_m"):
    import requests
    r = requests.post(f"{base}/v1/chat/completions", timeout=180, json={
        "model": model,
        "messages": [{"role": "user", "content": prompt}],
        "max_tokens": max_tokens,
        "temperature": temperature,
    })
    return r.json()
```

## After a bench restart

Two things can make D3 look broken even when the model is fine:

1. **The RAN deployments stay at 0 replicas** (they keep the state they had before the reboot). Bring them back in order:
   ```bash
   k3s kubectl scale deploy/oai-gnb --replicas=1
   k3s kubectl rollout status deploy/oai-gnb --timeout=120s
   k3s kubectl scale deploy/oai-nr-ue --replicas=1
   # wait for the tunnel
   ip -4 -br addr show oaitun_ue1
   ```
2. **The LLM host came back on a different DHCP address** (or is still booting). `infra/exp/llm-endpoint.sh`
   probes the known addresses, then the Jetson, then scans the LAN; confirm with `MODE=preview` and look for the
   `info ...` line. If OpenCode itself lost the provider, update `baseURL` in `~/.config/opencode/opencode.jsonc`
   (or set the DHCP reservation above so the address never changes).

A healthy preview ends with `== preview OK` and eight PASS lines.

## References

- Primary model: KU-DFI/TelecomGPT-R1 (GGUF, llama.cpp)
- Fallback: Ollama on Jetson Orin NX, model `telecomgpt-r1:q3_k_m`
- D3 demo: `docs/product/demos/D3-telecomgpt-edge/CLAIM.md`
- Script: `infra/exp/exp03-llm-edge.sh`

---
*Last updated: 2026-11-25*
