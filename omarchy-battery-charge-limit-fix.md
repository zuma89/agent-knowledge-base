# Omarchy Battery Charge Limit (80%) Fix

## Problem
On this machine (ASUS Zenbook 14 UX3405CA, BAT0), the power panel showed the charge limit as unsupported, so the **Charge to only 80%** toggle did nothing.

## Root Cause
- UPower 1.91 reports `ChargeThresholdSupported=false` for BAT0, even though the kernel exposes `/sys/class/power_supply/BAT0/charge_control_end_threshold` (asus-wmi). The sysfs file has no `charge_control_start_threshold` companion.
- `/usr/bin/omarchy-battery-limit` only acted through UPower (`EnableChargeThreshold`), so it reported `supported 0`. The shell panel reads that output and hid the toggle.
- Writing the sysfs file needs root. The original fallback idea used `sudo -n tee` with a sudoers rule. That is still the write path.

## Fix Applied
1. `/usr/bin/omarchy-battery-limit` patched (backup of the original: `$CLAUDE_JOB_DIR/tmp/omarchy-battery-limit.orig`). When UPower reports no supported battery, the script falls back to `charge_control_end_threshold`:
   - `status`, `status --shell`: read sysfs (`on` when below 100, `once`/`off` otherwise).
   - `on` writes 80, `off`/`once` write 100, via `sudo -n tee <sysfs path>`, then reads back to verify.
   - The shell refreshes through `omarchy-shell -q battery refreshChargeLimit`, which the script already calls.
2. Boot persistence: `/etc/systemd/system/battery-charge-limit.service` (oneshot, `WantedBy=multi-user.target`). It waits up to 30 s for `/sys/class/power_supply/BAT*/charge_control_end_threshold` and writes `80`. Enable with `sudo systemctl enable --now battery-charge-limit.service`.
   A udev rule (`ACTION=="add"`) was tried first and does not work: the kernel creates the threshold attribute after the `add` event, so the write fails silently ("No such file or directory").

## Sudo
The sysfs write needs `sudo -n`. Passwordless sudo is enabled for this user. If that is removed, add:
```sudoers
%wheel ALL=(root) NOPASSWD: /usr/bin/tee /sys/class/power_supply/BAT*/charge_control_end_threshold
```
Validate with `sudo visudo -cf <file>`.

## Caveat
Boot race confirmed on reboot: UPower reports `ChargeThresholdSupported=false` until restarted. The sysfs fallback covers it.
`/usr/bin/omarchy-battery-limit` belongs to the `omarchy` package. A package update will overwrite the patch. Re-apply from the backup diff, or report upstream (omarchy-contribute).

## Verification
- `omarchy-battery-limit status --shell` prints `supported 1`, `mode threshold`, `end 80`.
- `omarchy-battery-limit off` gives sysfs `100`; `on` gives `80`; `once` gives `100` plus the once-file.
- `cat /sys/class/power_supply/BAT0/charge_control_end_threshold` matches the panel.
