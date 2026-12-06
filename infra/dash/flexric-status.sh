#!/bin/bash
# FlexRIC status collector for dashboard integration
# Outputs JSON with FlexRIC/Near-RT RIC status

FLEXRIC_DIR="${FLEXRIC_DIR:-~/R-D-Testbed/flexric}"
FLEXRIC_BIN="${FLEXRIC_DIR}/build/examples/ric/nearRT-RIC"
FLEXRIC_CONF="${FLEXRIC_DIR}/flexric.conf"

# Check if nearRT-RIC is running
check_ric_running(){
    if pgrep -f "nearRT-RIC" >/dev/null 2>&1; then
        echo "running"
    else
        echo "stopped"
    fi
}

# Get E2 connections (if available)
get_e2_connections(){
    # This would parse nearRT-RIC logs or use a management API
    # For now, return empty
    echo "[]"
}

# Get xApp status (if available)
get_xapp_status(){
    # This would query the xApp database or management interface
    # For now, return empty
    echo "[]"
}

# Main
ric_status=$(check_ric_running)
e2_conns=$(get_e2_connections)
xapp_status=$(get_xapp_status)

cat <<EOF
{
    "ric_status": "$ric_status",
    "ric_binary": "$FLEXRIC_BIN",
    "ric_config": "$FLEXRIC_CONF",
    "e2_connections": $e2_conns,
    "xapps": $xapp_status,
    "timestamp": "$(date -u +%FT%TZ)"
}
EOF
