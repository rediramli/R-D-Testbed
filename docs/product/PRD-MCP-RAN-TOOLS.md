# PRD: MCP Tools for RAN Control Plane Visibility

**Date**: 2026-11-23  
**Version**: 1.0  
**Status**: Draft  
**Author**: R-D-Testbed Team

---

## 1. Problem Statement

Saat ini di testbed kita:
- **Tidak ada** tools untuk decode E1AP, F1AP, E2AP messages secara real-time
- **Tidak ada** programmatic access ke RAN control plane messages
- **Tidak ada** AI/LLM-friendly interface untuk query RAN signaling
- Dashboard hanya show **status** (running/stopped), tidak ada **message-level visibility**

## 2. Target

Buat **MCP (Model Context Protocol) tools** yang memungkinkan:
- Decode E1AP, F1AP, E2AP messages
- Query RAN signaling state
- Inspect xApp-RIC interactions
- Programmatic access via HTTP API
- AI/LLM dapat "bertanya" tentang RAN signaling

## 3. Use Cases

### UC-1: Decode E2AP Message
**User**: "Decode the E2AP message from this hex dump"  
**Tool**: `e2ap_decode`  
**Output**: Structured JSON dengan IE breakdown, RAN function ID, message type

### UC-2: Query xApp Status
**User**: "What xApps are running and what's their status?"  
**Tool**: `xapp_list`  
**Output**: List of xApps dengan status, E2 subscriptions, RIC services

### UC-3: Inspect E2 Subscriptions
**User**: "Show me all E2 subscriptions for Near-RT RIC"  
**Tool**: `e2_subscription_list`  
**Output**: Subscription IDs, RAN functions, RIC services, filters

### UC-4: Trace E2 Messages
**User**: "Show me the last 10 E2 messages from gNB to Near-RT RIC"  
**Tool**: `e2_trace_query`  
**Output**: Timestamped messages dengan direction, type, payload

### UC-5: Query RAN State
**User**: "What's the current RRC state of UE with RNTI=12345?"  
**Tool**: `ran_ue_context_get`  
**Output**: RRC state, bearer info, measurement configs

## 4. Technical Requirements

### 4.1 Protocol Support
- **E2AP**: O-RAN E2 Application Protocol (E2AP v1.0, v2.0)
- **F1AP**: NGAP for F1 interface (TS 38.473)
- **E1AP**: E1 Application Protocol (TS 37.483)
- **NGAP**: NextGen Application Protocol (TS 38.413)

### 4.2 Message Decoding
- **ASN.1 decoding** untuk semua protocol di atas
- **Hex → structured JSON** conversion
- **IE-level breakdown** dengan type, criticality, presence
- **Reference to 3GPP spec** (TS number, section)

### 4.3 API Design
```
GET  /api/mcp/tools              # List available tools
POST /api/mcp/tool/{tool_name}   # Execute a tool
GET  /api/mcp/schemas            # Get tool schemas
```

### 4.4 Tool Schema Format
```json
{
  "name": "e2ap_decode",
  "description": "Decode E2AP message from hex dump",
  "input_schema": {
    "type": "object",
    "properties": {
      "hex_dump": {"type": "string", "description": "Hex-encoded E2AP message"},
      "direction": {"type": "string", "enum": ["RIC_INDICATION", "RIC_CONTROL", "E2_SETUP"]}
    },
    "required": ["hex_dump"]
  },
  "output_schema": {
    "type": "object",
    "properties": {
      "message_type": {"type": "string"},
      "ies": {"type": "array"},
      "spec_reference": {"type": "string"}
    }
  }
}
```

## 5. Implementation Approach

### Phase 1: Foundation (Week 1-2)
- [ ] Setup MCP server framework (Python/Node.js)
- [ ] Implement ASN.1 decoder untuk E2AP
- [ ] Create basic HTTP API
- [ ] Test dengan sample E2AP messages

### Phase 2: Core Tools (Week 3-4)
- [ ] `e2ap_decode` tool
- [ ] `e1ap_decode` tool
- [ ] `f1ap_decode` tool
- [ ] `ngap_decode` tool
- [ ] Add schema validation

### Phase 3: State & Query Tools (Week 5-6)
- [ ] `xapp_list` tool
- [ ] `e2_subscription_list` tool
- [ ] `ran_ue_context_get` tool
- [ ] `e2_trace_query` tool
- [ ] Integrate dengan FlexRIC

### Phase 4: AI Integration (Week 7-8)
- [ ] Natural language interface
- [ ] Context-aware responses
- [ ] 3GPP spec reference linking
- [ ] Dashboard integration

## 6. Success Metrics

| Metric | Target |
|--------|--------|
| Number of tools | ≥ 10 |
| Protocol coverage | E2AP, E1AP, F1AP, NGAP |
| Decoding accuracy | 100% untuk known messages |
| API latency | < 500ms untuk decode |
| AI query success rate | > 90% |

## 7. Dependencies

- **asn1c** — ASN.1 compiler (sudah ada di REDLAB)
- **FlexRIC** — E2AP specs & message formats
- **O-RAN WG3 specs** — E2AP, E2SM definitions
- **3GPP TS** — 38.413 (NGAP), 38.473 (F1AP), 37.483 (E1AP)

## 8. Risks & Mitigations

| Risk | Impact | Mitigation |
|------|--------|------------|
| ASN.1 decoding complexity | High | Start dengan E2AP only, expand later |
| FlexRIC integration | Medium | Use existing flexric-status.sh as base |
| Performance at scale | Low | Cache decoded messages, async processing |
| Spec version mismatches | Medium | Version-tag all decoders |

---

## 9. References

- **ClaudIA 5GC MCP** — https://www.claudia5gc.dev/
- **O-RAN WG3** — E2AP specification
- **3GPP TS 38.413** — NGAP
- **3GPP TS 38.473** — F1AP
- **3GPP TS 37.483** — E1AP

---

*This PRD is living document. Update as implementation progresses.*