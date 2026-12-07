# PRD: SRS Monitoring xApp Testing

**Date**: 2026-11-24  
**Version**: 1.0  
**Status**: Draft  
**Author**: R-D-Testbed Team  
**Source**: https://www.telcofabric.co/artifacts/07-xapp-oran-llc-srs-moni/

---

## 1. Executive Summary

This PRD defines the testing of the **SRS Monitoring xApp** from TelcoFabric. The xApp enables real-time monitoring of uplink Sounding Reference Signals (SRS) through the O-RAN E2 interface using the Low Layer Control (LLC) Service Model.

**Key objectives**:
1. Build the xApp from source
2. Integrate with FlexRIC Near-RT RIC
3. Test E2SM-LLC subscription and indication
4. Validate SRS measurement monitoring
5. Document performance and integration findings

---

## 2. Background

### 2.1 What is SRS?
Sounding Reference Signals (SRS) are uplink reference signals transmitted by UEs to enable the gNB to:
- Estimate uplink channel quality
- Perform beamforming and precoding
- Support UL-MIMO and MU-MIMO
- Enable frequency-selective scheduling

### 2.2 Why Monitor SRS?
- **Radio Resource Management**: Optimize PRB allocation based on channel quality
- **Beam Management**: Track UE mobility and adjust beamforming
- **QoS Optimization**: Maintain target SINR through adaptive modulation
- **Network Slicing**: Ensure slice-specific QoS requirements

### 2.3 O-RAN LLC SM
The Low Layer Control (LLC) Service Model provides:
- Near-real-time access to L1/L2 RAN functions
- RIC INDICATION for measurements
- RIC CONTROL for configuration changes
- E2AP message encoding/decoding

---

## 3. xApp Overview

### 3.1 Source Information
| Attribute | Value |
|-----------|-------|
| **Name** | Uplink Sounding Reference Signal Monitoring xApp |
| **Source** | TelcoFabric |
| **URL** | https://www.telcofabric.co/artifacts/07-xapp-oran-llc-srs-moni/ |
| **Author** | Mikel Irazabal |
| **Category** | xApp (Near-RT RIC) |
| **Interface** | E2 (E2SM-LLC) |
| **Status** | develop |

### 3.2 Expected Functionality
1. **E2 Connection**: Establish E2 connection with E2 node (gNB)
2. **Subscription**: Subscribe to SRS measurements via RIC SUBSCRIPTION REQUEST
3. **Monitoring**: Receive RIC INDICATION with SRS measurements
4. **Processing**: Parse and analyze SRS power, quality, timing
5. **Logging**: Record measurements for analysis

### 3.3 Required Interfaces
- **E2 Interface**: E2AP messages (RIC INDICATION, RIC CONTROL)
- **E2SM-LLC**: Low Layer Control Service Model
- **FlexRIC iApp**: xApp lifecycle management (init, run, stop)

---

## 4. Test Environment

### 4.1 Hardware
| Component | Specification |
|-----------|---------------|
| **Near-RT RIC Host** | REDLAB (Lenovo P3 Ultra SFF, Core Ultra 9) |
| **E2 Agent** | emu_agent_gnb (FlexRIC emulator) |
| **Memory** | 32GB RAM |
| **Storage** | NVMe SSD |

### 4.2 Software Stack
| Layer | Component | Version |
|-------|-----------|---------|
| OS | Ubuntu | 22.04 LTS |
| RIC Platform | FlexRIC | latest (with E2 agent fix) |
| E2AP | O-RAN WG3 | E2AP v2.0 |
| Service Model | E2SM-LLC | (to be confirmed) |
| xApp Runtime | FlexRIC iApp | C/C++ |

### 4.3 Network Configuration
```
Near-RT RIC: 127.0.0.1:36423 (E2AP), 36424 (iApp)
E2 Agent:    127.0.0.1:36423 (E2AP)
Local models: ~/flexric-local/ (libkpm_sm.so, librc_sm.so, etc.)
```

---

## 5. Test Scenarios

### 5.1 Build and Compilation
**Objective**: Verify xApp source compiles with FlexRIC SDK

**Steps**:
1. Clone/download xApp source from TelcoFabric
2. Review CMakeLists.txt / Makefile
3. Build with FlexRIC SDK
4. Check for compilation errors/warnings

**Success Criteria**:
- ✅ Build completes without errors
- ✅ xApp binary produced (e.g., `srs_monitor_xapp.so`)
- ✅ No critical warnings

### 5.2 xApp Loading
**Objective**: Verify xApp loads into Near-RT RIC

**Steps**:
1. Start E2 agent emulator
2. Start Near-RT RIC with xApp path
3. Check RIC logs for xApp initialization
4. Verify iApp interface connection

**Success Criteria**:
- ✅ xApp loads without errors
- ✅ iApp interface initialized
- ✅ No segmentation faults

### 5.3 E2 Connection
**Objective**: Verify E2 SETUP between RIC and E2 agent

**Steps**:
1. E2 agent sends E2 SETUP REQUEST
2. RIC processes and responds
3. Verify Transaction ID matching

**Success Criteria**:
- ✅ E2 SETUP complete
- ✅ RAN Function IDs negotiated
- ✅ SCTP association established

### 5.4 RIC Subscription
**Objective**: Subscribe to SRS measurements

**Steps**:
1. xApp sends RIC SUBSCRIPTION REQUEST
2. E2 agent acknowledges
3. Verify subscription ID assigned

**Success Criteria**:
- ✅ Subscription accepted
- ✅ RIC Subscription ID allocated
- ✅ Report type: periodic or event-triggered

### 5.5 RIC Indication (SRS Monitoring)
**Objective**: Receive and parse SRS measurements

**Steps**:
1. E2 agent generates simulated SRS measurements
2. Sends RIC INDICATION to RIC
3. xApp receives and processes
4. Log measurements

**Success Criteria**:
- ✅ RIC INDICATION received
- ✅ SRS measurements parsed correctly
- ✅ No message loss

### 5.6 Performance Testing
**Objective**: Measure xApp performance

**Metrics**:
- Latency: INDICATION → processing → log
- Throughput: measurements per second
- CPU usage
- Memory footprint

**Success Criteria**:
- ✅ Latency < 10ms (Near-RT requirement)
- ✅ CPU < 10% single core
- ✅ Memory < 100MB

---

## 6. Test Procedures

### 6.1 Pre-conditions
1. FlexRIC built and E2 agent fix applied
2. Service models in `~/flexric-local/`
3. xApp source downloaded
4. Test environment ready

### 6.2 Step-by-Step

#### Step 1: Build xApp
```bash
cd ~/R-D-Testbed
git clone <xapp-repo-url>
cd srs-monitoring-xapp
mkdir build && cd build
cmake .. -DCMAKE_PREFIX_PATH=~/R-D-Testbed/flexric
make -j$(nproc)
```

#### Step 2: Start E2 Agent
```bash
cd ~/R-D-Testbed/flexric/build/examples/emulator/agent
./emu_agent_gnb -p ~/flexric-local/ -c flexric.conf \
  -a 127.0.0.1 -e 36423 -x 36424 &
AGENT_PID=$!
```

#### Step 3: Start Near-RT RIC with xApp
```bash
cd ~/R-D-Testbed/flexric/build/examples/ric
./nearRT-RIC -p ~/flexric-local/ -c flexric.conf \
  -a 127.0.0.1 -e 36423 -x 36424 \
  --xapp-path ~/R-D-Testbed/srs-monitoring-xapp/build/ &
RIC_PID=$!
```

#### Step 4: Monitor Logs
```bash
# Check RIC logs for xApp loading
tail -f /tmp/nearrt-ric.log | grep -i "xapp\|srs\|subscription"

# Check E2 agent logs
tail -f /tmp/e2-agent.log | grep -i "e2-setup\|subscription"
```

#### Step 5: Simulate SRS Measurements
Use E2 agent test mode or send synthetic RIC INDICATION:
```bash
# If agent supports test mode
echo "TEST SRS POWER -80 dBm" > /tmp/e2-agent-control
```

#### Step 6: Validate
- Check xApp logs for SRS measurements
- Verify measurement values are reasonable
- Check no errors in RIC or agent logs

#### Step 7: Cleanup
```bash
kill $RIC_PID $AGENT_PID
```

---

## 7. Expected Artifacts

| Artifact | Location | Description |
|----------|----------|-------------|
| Build log | `build.log` | Compilation output |
| RIC log | `/tmp/nearrt-ric.log` | Near-RT RIC runtime log |
| E2 agent log | `/tmp/e2-agent.log` | E2 agent runtime log |
| Test report | `TEST-REPORT-SRS.md` | Results and analysis |
| Screenshots | `screenshots/` | Log captures, metrics |

---

## 8. Success Criteria

| Category | Metric | Target |
|----------|--------|--------|
| Build | Compilation | ✅ No errors |
| Runtime | xApp loading | ✅ Loads without crash |
| E2 | Connection | ✅ E2 SETUP complete |
| E2 | Subscription | ✅ RIC SUBSCRIPTION accepted |
| E2 | Indication | ✅ RIC INDICATION received |
| Performance | Latency | < 10ms |
| Performance | CPU | < 10% |
| Performance | Memory | < 100MB |

---

## 9. Risks and Mitigations

| Risk | Impact | Mitigation |
|------|--------|------------|
| xApp source not available | High | Contact TelcoFabric author, find alternative |
| E2SM-LLC not supported | High | Use E2SM-KPM as fallback |
| Build failures | Medium | Debug CMake, check dependencies |
| No SRS data in emulator | Medium | Use synthetic/test data |
| Performance too slow | Low | Document findings, optimize later |

---

## 10. Timeline

| Week | Activity | Deliverable |
|------|----------|-------------|
| Week 1 | Download, build, initial test | Build report |
| Week 2 | E2 integration, subscription test | Test report v1 |
| Week 3 | Performance testing, optimization | Test report v2 |
| Week 4 | Documentation, PR to repo | Final report + PR |

---

## 11. References

- **TelcoFabric**: https://www.telcofabric.co/artifacts/07-xapp-oran-llc-srs-moni/
- **O-RAN WG3**: E2AP, E2SM-LLC specifications
- **FlexRIC**: https://github.com/duranta-project/flexric
- **3GPP TS 38.211**: NR Physical channels and modulation (SRS definition)
- **3GPP TS 38.214**: NR Physical layer procedures (SRS configuration)

---

*This PRD will be updated as testing progresses. Final results will be published as a Demo Kit contribution.*