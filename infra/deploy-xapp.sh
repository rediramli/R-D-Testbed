#!/usr/bin/env bash
# Deploy SRS Monitoring xApp to Near-RT RIC on P3 Tiny
# Usage: bash infra/deploy-xapp.sh [xapp-name]
set -u

XAPP_NAME=${1:-xapp_oran_llc_moni_srs}
XAPP_BINARY="xapp_sdk/build/src/dev/c/${XAPP_NAME}"
XAPP_CONFIG="xapp_sdk/conf/${XAPP_NAME}.yaml"
P3_TINY="root@10.42.0.2"
RIC_SM_DIR="/usr/local/lib/flexric/"

echo "=== Deploy ${XAPP_NAME} to P3 Tiny ==="

# 1. Check binary exists
if [ ! -f "$XAPP_BINARY" ]; then
    echo "ERROR: Binary not found: $XAPP_BINARY"
    echo "Run: cd xapp_sdk && mkdir -p build && cd build && cmake .. && make $XAPP_NAME"
    exit 1
fi

# 2. Check config exists
if [ ! -f "$XAPP_CONFIG" ]; then
    echo "ERROR: Config not found: $XAPP_CONFIG"
    exit 1
fi

# 3. Copy binary to P3 Tiny
echo "Copying binary to P3 Tiny..."
scp "$XAPP_BINARY" "$P3_TINY:$RIC_SM_DIR/" || {
    echo "ERROR: Failed to copy binary. Check SSH access to $P3_TINY"
    exit 1
}

# 4. Copy config to P3 Tiny
echo "Copying config to P3 Tiny..."
scp "$XAPP_CONFIG" "$P3_TINY:/etc/flexric/" || {
    echo "ERROR: Failed to copy config"
    exit 1
}

# 5. Set permissions
echo "Setting permissions..."
ssh "$P3_TINY" "chmod 755 $RIC_SM_DIR/$XAPP_NAME && chmod 644 /etc/flexric/${XAPP_NAME}.yaml"

# 6. Verify deployment
echo "Verifying deployment..."
ssh "$P3_TINY" "ls -lh $RIC_SM_DIR/$XAPP_NAME"

echo ""
echo "=== Deployment complete ==="
echo "Binary: $RIC_SM_DIR/$XAPP_NAME"
echo "Config: /etc/flexric/${XAPP_NAME}.yaml"
echo ""
echo "Next steps:"
echo "1. Ensure Near-RT RIC is running on P3 Tiny"
echo "2. Configure RIC to load this xApp (check FlexRIC documentation)"
echo "3. Run: bash infra/deploy-xapp.sh xapp_oran_llc_moni_srs"
