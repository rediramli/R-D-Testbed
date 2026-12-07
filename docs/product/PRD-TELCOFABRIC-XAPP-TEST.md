# PRD: TelcoFabric xApp Testing

**Date**: 2026-11-23  
**Version**: 1.0  
**Status**: Draft  
**Author**: R-D-Testbed Team

---

## 1. Overview

TelcoFabric (https://www.telcofabric.co/) adalah portal open-source untuk xApps, rApps, AI agents, dan dataset O-RAN. Kita bisa **download, build, test** xApps dari sana dan **document hasilnya** untuk komunitas.

## 2. Target xApps untuk Testing

### 2.1 Uplink Sounding Reference Signal (SRS) Monitoring xApp
- **URL**: https://www.telcofabric.co/artifacts/07-xapp-oran-llc-srs-moni/
- **Type**: xApp (Near-RT RIC)
- **Interface**: E2 (LLC SM)
- **Function**: Real-time monitoring of SRS and PHY measurements
- **Relevansi**: Radio resource management, beamforming

### 2.2 Service Level Agreement (SLA) rApp
- **URL**: https://www.telcofabric.co/artifacts/01-sla-rapp/
- **Type**: rApp (Non-RT RIC)
- **Interface**: A1
- **Function**: SLA enforcement via A1 policy
- **Relevansi**: Network slicing, QoS management

### 2.3 AUTO-RAN Agents
- **Monitoring Agent**: Autonomous RAN monitoring
- **Validation Agent**: Configuration validation
- **Config Planner Agent**: RAN configuration planning

## 3. Testing Framework

### 3.1 Environment
- **Near-RT RIC**: FlexRIC (fixed E2 agent)
- **E2 Agent**: emu_agent_gnb (local)
- **Service Models**: KPM, RC, LLC (if available)
- **xApp Runtime**: FlexRIC iApp interface

### 3.2 Test Scenarios

#### Scenario 1: SRS Monitoring xApp
1. Build xApp dari source code
2. Load ke FlexRIC nearRT-RIC
3. Subscribe ke E2SM-LLC (Low Layer Control)
4. Monitor SRS measurements
5. Validate RIC INDICATION messages

#### Scenario 2: SLA rApp
1. Build rApp dari source code
2. Connect ke Non-RT RIC (jika available)
3. Send A1 policy untuk SLA enforcement
4. Validate network slicing behavior

#### Scenario 3: AUTO-RAN Agents
1. Run agent sebagai standalone process
2. Connect ke FlexRIC via E2/A1
3. Test monitoring, validation, planning functions

## 4. Deliverables

Per xApp:
1. **Build report** — compile status, dependencies
2. **Test report** — functionality validation
3. **Integration notes** — how it works with FlexRIC
4. **Performance metrics** — latency, throughput, resource usage
5. **Recommendation** — adopt / modify / reject

## 5. Timeline

| Week | Activity |
|------|----------|
| 1 | Download & build SRS Monitoring xApp |
| 2 | Test SRS Monitoring dengan E2SM-LLC |
| 3 | Download & build SLA rApp |
| 4 | Test SLA rApp dengan A1 interface |
| 5-6 | Test AUTO-RAN agents |
| 7-8 | Document results, publish to community |

## 6. Success Criteria

- ✅ At least 2 xApps/rApps successfully built and tested
- ✅ E2 communication working (RIC SUBSCRIPTION, INDICATION, CONTROL)
- ✅ Performance metrics collected
- ✅ Results documented dan shared

## 7. References

- TelcoFabric: https://www.telcofabric.co/
- O-RAN WG3: E2AP, E2SM specifications
- FlexRIC: https://github.com/duranta-project/flexric

---

*This PRD enables us to test and validate open-source xApps from the O-RAN community.*