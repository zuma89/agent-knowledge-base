# Omarchy Battery Charge Limit (80%) Menubar Toggle Fix

## Problem
Toggling **Charge to only 80%** from the Omarchy menubar power panel fails once any temporary `sudo` elevation expires.

## Root Cause
- On systems where UPower does not report `ChargeThresholdSupported=true`, `/usr/share/omarchy/bin/omarchy-battery-limit` falls back to writing `/sys/class/power_supply/BAT*/charge_control_end_threshold` via `sudo -n tee "$f"`.
- Because the menubar runs `omarchy-battery-limit` non-interactively, `sudo -n` fails with a password prompt required unless a permanent `NOPASSWD` rule exists in `/etc/sudoers.d/`.
- Additionally, the kernel sysfs `charge_control_end_threshold` resets to `100` on reboot unless persisted via udev or systemd.

## Permanent Fix

### 1. Allow `omarchy-battery-limit` to write the sysfs threshold without a password
Create `/etc/sudoers.d/omarchy-battery-limit` (`0440`, `root:root`):

```sudoers
%wheel ALL=(root) NOPASSWD: /usr/bin/tee /sys/class/power_supply/BAT*/charge_control_end_threshold
```

Validate with:
```bash
sudo visudo -cf /etc/sudoers.d/omarchy-battery-limit
```

### 2. Persist the 80% charge limit across reboots
Create `/etc/udev/rules.d/99-battery-charge-limit.rules`:

```udev
ACTION=="add|change", SUBSYSTEM=="power_supply", KERNEL=="BAT*", ATTR{charge_control_end_threshold}="80"
```

Reload udev rules:
```bash
sudo udevadm control --reload-rules
```

## Verification
- `omarchy-battery-limit toggle` and `omarchy-battery-limit status` toggle cleanly between `on` and `off` without a password prompt.
- `omarchy-battery-limit on` sets the limit to `80` (`omarchy-battery-limit status` outputs `on`).
