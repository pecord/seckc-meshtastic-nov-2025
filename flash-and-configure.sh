#!/bin/bash

# SecKC Device Firmware Flash and Configuration Script
# This script:
# 1. Enters DFU mode
# 2. Flashes firmware (.uf2 file)
# 3. Waits for device to reboot
# 4. Applies configuration
# 5. Verifies settings

set -e

# Color codes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Configuration
FIRMWARE_FILE="firmware-thinknode_m1-2.6.11.60ec05e.uf2"
EXPECTED_FIRMWARE_VERSION="2.6.11.60ec05e"
CONFIG_FILE="seckc-minimal-config.yaml"
BOOT_VOLUME_NAMES=("ELECROWBOOT" "NICENANOBOOT" "NRF52BOOT" "FEATHERBOOT")
MAX_WAIT_TIME=60  # seconds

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

# Check for required tools
check_dependencies() {
    local missing_tools=()
    
    print_info "Checking for required tools..."
    
    # Check for meshtastic CLI
    if ! command -v meshtastic &> /dev/null; then
        missing_tools+=("meshtastic")
    else
        print_success "meshtastic CLI found"
    fi
    
    # Check for Python (required for meshtastic)
    if ! command -v python3 &> /dev/null; then
        missing_tools+=("python3")
    fi
    
    # If there are missing tools, provide installation instructions
    if [ ${#missing_tools[@]} -gt 0 ]; then
        echo ""
        print_error "Missing required tools: ${missing_tools[*]}"
        echo ""
        print_info "Installation instructions:"
        echo ""
        
        for tool in "${missing_tools[@]}"; do
            case $tool in
                meshtastic)
                    echo "  📦 Meshtastic CLI:"
                    echo "     pip install meshtastic"
                    echo "     or"
                    echo "     pipx install meshtastic"
                    echo ""
                    ;;
                python3)
                    echo "  🐍 Python 3:"
                    echo "     macOS: brew install python3"
                    echo "     or download from: https://www.python.org/downloads/"
                    echo ""
                    ;;
            esac
        done
        
        print_info "After installing, please run this script again."
        exit 1
    fi
    
    print_success "All required tools are installed"
    echo ""
}

# Check if firmware file exists
check_firmware() {
    if [ ! -f "$FIRMWARE_FILE" ]; then
        print_error "Firmware file not found: $FIRMWARE_FILE"
        exit 1
    fi
    print_success "Firmware file found: $FIRMWARE_FILE"
}

# Enter DFU mode
enter_dfu_mode() {
    print_info "Entering DFU mode..."
    if meshtastic --enter-dfu 2>&1 | grep -q "Telling node to enable DFU mode"; then
        print_success "Device entering DFU mode"
        return 0
    else
        print_error "Failed to enter DFU mode"
        return 1
    fi
}

# Wait for bootloader volume to appear
wait_for_bootloader() {
    print_info "Waiting for bootloader volume to appear..." >&2
    local elapsed=0
    
    while [ $elapsed -lt $MAX_WAIT_TIME ]; do
        for volume_name in "${BOOT_VOLUME_NAMES[@]}"; do
            if [ -d "/Volumes/$volume_name" ]; then
                # Wait a bit more to ensure volume is fully mounted
                sleep 2
                if [ -d "/Volumes/$volume_name" ]; then
                    print_success "Bootloader volume found: $volume_name" >&2
                    echo "$volume_name"
                    return 0
                fi
            fi
        done
        sleep 1
        elapsed=$((elapsed + 1))
    done
    
    print_error "Bootloader volume did not appear within $MAX_WAIT_TIME seconds" >&2
    print_info "Available volumes:" >&2
    ls -1 /Volumes/ >&2
    return 1
}

# Flash firmware
flash_firmware() {
    local boot_volume=$1
    local volume_path="/Volumes/$boot_volume"
    
    print_info "=========================================="
    print_info "Flashing firmware to $boot_volume"
    print_info "=========================================="
    
    print_info "Copying $FIRMWARE_FILE to $volume_path/"
    
    # Start the copy - device will disconnect during this, which causes I/O errors
    cp "$FIRMWARE_FILE" "$volume_path/" 2>&1 | grep -v "fcopyfile failed\|fchmod failed" || true
    
    # Check if the volume disappeared (indicates flashing started)
    sleep 2
    if [ ! -d "$volume_path" ]; then
        print_success "Firmware flashing started (device disconnected)"
        print_info "Device will automatically reboot after flashing..."
        return 0
    elif [ -f "$volume_path/$FIRMWARE_FILE" ]; then
        print_success "Firmware copied successfully"
        print_info "Device will automatically reboot after flashing..."
        return 0
    else
        print_error "Failed to copy firmware - volume still present but file not found"
        return 1
    fi
}

# Wait for device to reboot and reconnect
wait_for_device() {
    print_info "Waiting for device to reboot and reconnect..."
    local elapsed=0
    local max_wait=30
    
    # Wait for volume to disappear (indicates flashing started)
    sleep 5
    
    while [ $elapsed -lt $max_wait ]; do
        if meshtastic --info &> /dev/null; then
            print_success "Device reconnected!"
            return 0
        fi
        sleep 2
        elapsed=$((elapsed + 2))
        echo -ne "\rWaiting... ${elapsed}s / ${max_wait}s"
    done
    
    echo ""
    print_error "Device did not reconnect within $max_wait seconds"
    return 1
}

# Verify firmware version
verify_firmware() {
    print_info "=========================================="
    print_info "Verifying Firmware Version"
    print_info "=========================================="
    
    local device_info=$(meshtastic --info 2>&1)
    local firmware_version=$(echo "$device_info" | grep "firmwareVersion" | grep -oE '2\.[0-9]+\.[0-9]+\.[a-z0-9]+' | head -1)
    
    if [ -z "$firmware_version" ]; then
        print_warning "Could not determine firmware version"
        return 1
    fi
    
    print_info "Current firmware version: $firmware_version"
    
    if [ "$firmware_version" = "$EXPECTED_FIRMWARE_VERSION" ]; then
        print_success "Firmware version matches expected: $EXPECTED_FIRMWARE_VERSION"
        return 0
    else
        print_warning "Firmware version mismatch"
        print_info "Expected: $EXPECTED_FIRMWARE_VERSION"
        print_info "Got: $firmware_version"
        return 1
    fi
}

# Apply configuration (calls the other script)
apply_configuration() {
    print_info "=========================================="
    print_info "Applying SecKC configuration"
    print_info "=========================================="
    
    if [ -f "./configure-seckc-device.sh" ]; then
        ./configure-seckc-device.sh
    else
        print_warning "Configuration script not found, skipping configuration"
        print_info "You can run ./configure-seckc-device.sh manually later"
    fi
}

# Main script
main() {
    echo ""
    print_info "SecKC Device Firmware Flash and Configuration"
    print_info "=============================================="
    echo ""
    
    # Check for required dependencies
    check_dependencies
    
    # Parse arguments
    SKIP_FLASH=false
    SKIP_CONFIG=false
    
    while [[ $# -gt 0 ]]; do
        case $1 in
            --skip-flash)
                SKIP_FLASH=true
                shift
                ;;
            --skip-config)
                SKIP_CONFIG=true
                shift
                ;;
            -h|--help)
                echo "Usage: $0 [OPTIONS]"
                echo ""
                echo "Options:"
                echo "  --skip-flash    Skip firmware flashing, only configure"
                echo "  --skip-config   Skip configuration, only flash firmware"
                echo "  -h, --help      Show this help message"
                echo ""
                exit 0
                ;;
            *)
                print_error "Unknown option: $1"
                exit 1
                ;;
        esac
    done
    
    # Flash firmware if not skipped
    if [ "$SKIP_FLASH" = false ]; then
        check_firmware
        
        # Check if device is connected
        print_info "Checking for connected device..."
        if ! meshtastic --info &> /dev/null; then
            print_error "No device detected. Please connect a Meshtastic device."
            exit 1
        fi
        print_success "Device detected"
        
        # Enter DFU mode
        if ! enter_dfu_mode; then
            exit 1
        fi
        
        # Wait for bootloader
        sleep 3
        BOOT_VOLUME=$(wait_for_bootloader)
        if [ -z "$BOOT_VOLUME" ]; then
            exit 1
        fi
        
        # Flash firmware
        if ! flash_firmware "$BOOT_VOLUME"; then
            exit 1
        fi
        
        # Wait for device to reboot
        if ! wait_for_device; then
            print_warning "Device may still be rebooting. Try running the configuration manually:"
            print_info "./configure-seckc-device.sh"
            exit 1
        fi
        
        # Give device a moment to fully initialize
        print_info "Waiting for device to fully initialize..."
        sleep 5
        
        # Verify firmware version
        if ! verify_firmware; then
            print_warning "Firmware verification had issues, but continuing..."
        fi
        echo ""
    fi
    
    # Apply configuration if not skipped
    if [ "$SKIP_CONFIG" = false ]; then
        apply_configuration
    fi
    
    echo ""
    print_success "All operations completed successfully!"
    echo ""
}

# Run main
main "$@"
