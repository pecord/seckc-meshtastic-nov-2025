#!/bin/bash

# SecKC Device Configuration Script
# Applies minimal YAML configuration and verifies settings

set -e

# Color codes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Expected values
EXPECTED_REGION="US"
EXPECTED_MQTT_ROOT="msh/US/SecKC"
EXPECTED_CHANNEL_0_NAME="LongFast"
EXPECTED_CHANNEL_1_NAME="SecKC"
EXPECTED_CHANNEL_1_PSK="gmxRZrmfBbuXMRnMRXDVkXSrWi+Ol8xe7lCdNP7Y8Lw="
EXPECTED_CHANNEL_2_NAME="SecKC-Test"
EXPECTED_CHANNEL_2_PSK="E9M0+GqAIFGJQs7An0Rud0TLxS/gte9MFF7QpLDIJQQ="

print_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[✓]${NC} $1"
}

print_error() {
    echo -e "${RED}[✗]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[!]${NC} $1"
}

# Check if meshtastic CLI is installed
if ! command -v meshtastic &> /dev/null; then
    print_error "Meshtastic CLI is not installed!"
    print_info "Install it with: pip install meshtastic"
    exit 1
fi

# Check if device is connected
print_info "Checking for connected device..."
if ! meshtastic --info &> /dev/null; then
    print_error "No Meshtastic device detected. Please connect a device."
    exit 1
fi
print_success "Device detected"

# Get device ID before configuration
print_info "Getting device ID..."
DEVICE_INFO=$(meshtastic --info 2>&1)
NODE_ID=$(echo "$DEVICE_INFO" | grep -oE '"id": "!\w+"' | head -1 | grep -oE '!\w+')
LAST_FOUR=$(echo "$NODE_ID" | tail -c 5)

if [ -z "$LAST_FOUR" ]; then
    print_warning "Could not determine device ID"
    LAST_FOUR="XXXX"
else
    print_info "Device ID: $NODE_ID (last 4: $LAST_FOUR)"
fi

# Apply configuration
print_info "=========================================="
print_info "Applying configuration from seckc-minimal-config.yaml"
print_info "=========================================="

if ! meshtastic --configure seckc-minimal-config.yaml; then
    print_error "Failed to apply configuration!"
    exit 1
fi

print_success "Configuration applied successfully"

# Wait for device to reboot and settings to fully commit
print_info "Waiting for device to reboot and settings to commit..."
sleep 10

# Set device owner name
print_info "Setting device owner name..."
meshtastic --set-owner "SecKC Contest $LAST_FOUR" --set-owner-short "$LAST_FOUR" > /dev/null 2>&1
sleep 2

print_success "Device owner set to: SecKC Contest $LAST_FOUR"

# Verify configuration
print_info "=========================================="
print_info "Verifying Configuration"
print_info "=========================================="

VERIFICATION_FAILED=0
DEVICE_INFO=$(meshtastic --info 2>&1)

# Verify channels
print_info "Checking channels..."

# Channel 0 - LongFast
if echo "$DEVICE_INFO" | grep -q "Index 0.*PRIMARY.*psk=default.*\"name\": \"$EXPECTED_CHANNEL_0_NAME\""; then
    print_success "Channel 0: $EXPECTED_CHANNEL_0_NAME (PRIMARY, default PSK)"
else
    print_error "Channel 0: Expected $EXPECTED_CHANNEL_0_NAME with default PSK"
    VERIFICATION_FAILED=1
fi

# Channel 1 - SecKC
if echo "$DEVICE_INFO" | grep -q "Index 1.*SECONDARY.*\"name\": \"$EXPECTED_CHANNEL_1_NAME\""; then
    if echo "$DEVICE_INFO" | grep -q "\"psk\": \"$EXPECTED_CHANNEL_1_PSK\""; then
        print_success "Channel 1: $EXPECTED_CHANNEL_1_NAME (SECONDARY, encrypted PSK)"
    else
        print_error "Channel 1: $EXPECTED_CHANNEL_1_NAME found but PSK doesn't match"
        VERIFICATION_FAILED=1
    fi
else
    print_error "Channel 1: Expected $EXPECTED_CHANNEL_1_NAME"
    VERIFICATION_FAILED=1
fi

# Channel 2 - SecKC-Test
if echo "$DEVICE_INFO" | grep -q "Index 2.*SECONDARY.*\"name\": \"$EXPECTED_CHANNEL_2_NAME\""; then
    if echo "$DEVICE_INFO" | grep -q "\"psk\": \"$EXPECTED_CHANNEL_2_PSK\""; then
        print_success "Channel 2: $EXPECTED_CHANNEL_2_NAME (SECONDARY, encrypted PSK)"
    else
        print_error "Channel 2: $EXPECTED_CHANNEL_2_NAME found but PSK doesn't match"
        VERIFICATION_FAILED=1
    fi
else
    print_error "Channel 2: Expected $EXPECTED_CHANNEL_2_NAME"
    VERIFICATION_FAILED=1
fi

# Verify LoRa region
print_info "Checking LoRa settings..."
if echo "$DEVICE_INFO" | grep -q "\"region\": \"$EXPECTED_REGION\""; then
    print_success "LoRa region: $EXPECTED_REGION"
else
    print_error "LoRa region: Expected $EXPECTED_REGION"
    VERIFICATION_FAILED=1
fi

# Verify MQTT settings
print_info "Checking MQTT settings..."

# Get MQTT-specific section for better parsing
MQTT_INFO=$(echo "$DEVICE_INFO" | grep -A 10 "mqtt" || echo "")

if echo "$MQTT_INFO" | grep -q "\"enabled\": true"; then
    print_success "MQTT: Enabled"
else
    print_warning "MQTT: Could not verify if enabled (may need more time to sync)"
fi

if echo "$MQTT_INFO" | grep -q "\"root\": \"$EXPECTED_MQTT_ROOT\""; then
    print_success "MQTT topic: $EXPECTED_MQTT_ROOT"
else
    print_warning "MQTT topic: Could not verify topic '$EXPECTED_MQTT_ROOT' (may need more time to sync)"
fi

if echo "$DEVICE_INFO" | grep -q "\"encryptionEnabled\": true"; then
    print_success "MQTT: Encryption enabled"
else
    print_warning "MQTT: Could not verify encryption status"
fi

# Verify device name
print_info "Checking device name..."
if echo "$DEVICE_INFO" | grep -q "Owner: SecKC Contest $LAST_FOUR"; then
    print_success "Device name: SecKC Contest $LAST_FOUR"
else
    print_warning "Device name: Could not verify (might need to wait for sync)"
fi

# Final result
echo ""
print_info "=========================================="
if [ $VERIFICATION_FAILED -eq 0 ]; then
    print_success "ALL VERIFICATION CHECKS PASSED!"
    print_info "=========================================="
    echo ""
    print_info "Device is ready for SecKC contest use."
    exit 0
else
    print_error "VERIFICATION FAILED - Some settings are incorrect"
    print_info "=========================================="
    echo ""
    print_info "Please review the errors above and check the device configuration."
    exit 1
fi
