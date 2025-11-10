# SecKC Meshtastic Device Setup - November 2025

Quick setup script for flashing and configuring Meshtastic devices for the SecKC November 2025 meeting.

## What This Does

- Flashes firmware (v2.6.11.60ec05e) to ThinkNode M1 devices
- Configures 3 channels: LongFast (primary), SecKC, SecKC-Test
- Sets LoRa region to US
- Configures MQTT (msh/US/SecKC)
- Names devices "SecKC Contest XXXX" based on device ID
- Verifies everything worked

## Prerequisites

**Required:**
- macOS (tested) or Linux
- Python 3
- Meshtastic CLI: `pip install meshtastic` or `pipx install meshtastic`

The script will check for these and tell you if anything is missing.

## Quick Start

### Complete Setup (Flash + Configure)
```bash
./flash-and-configure.sh
```

### Configure Only (Firmware Already Updated)
```bash
./flash-and-configure.sh --skip-flash
# or
./configure-seckc-device.sh
```

### Flash Only (Skip Configuration)
```bash
./flash-and-configure.sh --skip-config
```

## Files

- `flash-and-configure.sh` - Main script (does everything)
- `configure-seckc-device.sh` - Config + verification only
- `seckc-minimal-config.yaml` - Device settings
- `firmware-thinknode_m1-2.6.11.60ec05e.uf2` - Firmware file

## Expected Configuration

**Channels:**
- Index 0: LongFast (PRIMARY, default PSK)
- Index 1: SecKC (SECONDARY, encrypted)
- Index 2: SecKC-Test (SECONDARY, encrypted)

**Settings:**
- LoRa Region: US
- Channel: 20
- MQTT: msh/US/SecKC (encrypted)
- Device Name: SecKC Contest XXXX (last 4 of device ID)

## Troubleshooting

**"No device detected"**
- Connect device via USB
- Check cable is data-capable (not charge-only)

**"Firmware flashing failed"**
- I/O errors during flash are normal - device disconnects while flashing
- Wait 30 seconds for device to reconnect

**"MQTT verification failed"**
- Settings may need an additional reboot to fully persist
- Re-run configuration script to verify

## How It Works

1. **Dependency check** - Verifies meshtastic CLI is installed
2. **Enter DFU mode** - Device enters bootloader (appears as USB drive)
3. **Flash firmware** - Copy .uf2 file (device will disconnect mid-flash - this is normal!)
4. **Wait for reboot** - Device restarts with new firmware
5. **Apply config** - Uses YAML file to set all channels and settings
6. **Set device name** - Based on device ID
7. **Verify** - Checks all settings are correct

## Notes for Volunteers

- The script is idempotent - safe to run multiple times
- All output is color-coded: ✓ green = success, ✗ red = error, ! yellow = warning
- Each device takes ~2-3 minutes to complete
- If verification fails, check the specific errors and re-run

## Support

Questions? Check the Discord or ask another volunteer!
