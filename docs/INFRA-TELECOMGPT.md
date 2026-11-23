# TelecomGPT Inference Server

**Date**: 2026-11-23  
**Status**: ✅ Operational

## Server Details

| Attribute | Value |
|-----------|-------|
| **Host** | 10.42.0.153 |
| **Port** | 8080 |
| **Model** | TelecomGPT-R1 Q4_K_M |
| **Format** | GGUF (Q4_K - Medium quantization) |
| **Parameters** | ~26.9B (26,895,998,464) |
| **File size** | ~16.7GB (16,731,047,936 bytes) |
| **Context length** | 131,072 tokens (n_ctx) |
| **Vocabulary** | 248,320 tokens |
| **Embedding dim** | 5,120 |

## API Endpoints

### 1. List Models
```bash
GET http://10.42.0.153:8080/v1/models
```

### 2. Completion
```bash
POST http://10.42.0.153:8080/v1/completions
Content-Type: application/json

{
  "model": "TelecomGPT-R1 Q4_K_M",
  "prompt": "Your prompt here",
  "max_tokens": 100,
  "temperature": 0.1
}
```

## Test Result

**Test prompt**: "What is the purpose of the E2 interface in O-RAN?"  
**Response preview**: "The E2 interface in O-RAN is designed to enable near-real-time control and optimization of the radio access network (RAN). It allows the Near-RT RIC (RAN Intelligent Controller) to communicate with E2 nodes, such as gNBs (next-generation NodeBs), to manage and optimize radio resources efficiently."  
**Token usage**: 100 tokens  
**Status**: ✅ Working

## Performance Notes

- **Latency**: Previous tests showed 80-145s (too slow for real-time)
- **Use case**: Best for batch/async processing, not real-time decisions
- **Recommendation**: Use for D3 LLM edge evaluation, not for D1 closed-loop

## Integration with MCP Tools

The TelecomGPT server can be integrated into MCP tools as the inference backend:

```python
def call_telecomgpt(prompt, max_tokens=500, temperature=0.7):
    url = "http://10.42.0.153:8080/v1/completions"
    payload = {
        "model": "TelecomGPT-R1 Q4_K_M",
        "prompt": prompt,
        "max_tokens": max_tokens,
        "temperature": temperature
    }
    response = requests.post(url, json=payload, timeout=120)
    return response.json()
```

## References

- Model: KU-DFI/TelecomGPT-R1
- Format: GGUF (llama.cpp compatible)
- Quantization: Q4_K_M (4-bit with KV cache optimization)

---
*Last updated: 2026-11-23*