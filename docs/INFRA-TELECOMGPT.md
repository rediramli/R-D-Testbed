# TelecomGPT Inference Server

**Date**: 2026-11-23 (updated 2026-11-25)  
**Status**: ⚠️ Primary host offline — Jetson Ollama fallback in use

## Backends

| Role | Host | Port | Runtime | Model | Status |
|------|------|------|---------|-------|--------|
| Primary | 10.42.0.153 | 8080 | llama.cpp | TelecomGPT-R1 Q4_K_M | **offline since 2026-11-25** (host not on bench LAN; ARP fails, no host answers 8080 in a full 10.42.0.0/24 scan) |
| Fallback | 10.42.0.3 (Jetson Orin NX) | 11434 | Ollama | telecomgpt-r1:q3_k_m | ✅ up (13.3 GB, listens on `*:11434`) |

### Why the primary is offline
On 2026-11-25 REDLAB was restarted; the bench LAN itself is healthy (`10.42.0.1/24` up, `.2`, `.3`, `.79` reachable).
The llama.cpp host `10.42.0.153` does not answer ARP and no host on the bench LAN exposes port 8080, so the machine is
powered off, disconnected, or took a different DHCP address. Check the machine and its cable/switch port; once it is back,
tooling picks it up automatically (see below).

## Automatic backend selection

`infra/exp/exp03-llm-edge.sh` no longer hardcodes one host. With `LLM`/`MODEL` unset it probes:

1. `http://10.42.0.153:8080/v1/models` → uses `TelecomGPT-R1 Q4_K_M` if HTTP 200;
2. otherwise `http://10.42.0.3:11434/v1/models` → uses `telecomgpt-r1:q3_k_m` (Jetson Ollama);
3. otherwise falls back to the preferred host so the precondition check reports it.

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

## Primary host details (10.42.0.153, when online)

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
2. **The preferred LLM host is offline** (no DHCP lease, no ARP answer). The script falls back to the Jetson
   automatically; to confirm, run `MODE=preview` and look for the `info backend ...` line.

A healthy preview ends with `== preview OK` and eight PASS lines.

## References

- Primary model: KU-DFI/TelecomGPT-R1 (GGUF, llama.cpp)
- Fallback: Ollama on Jetson Orin NX, model `telecomgpt-r1:q3_k_m`
- D3 demo: `docs/product/demos/D3-telecomgpt-edge/CLAIM.md`
- Script: `infra/exp/exp03-llm-edge.sh`

---
*Last updated: 2026-11-25*
