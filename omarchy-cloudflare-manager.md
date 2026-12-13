# Omarchy Cloudflare Connection Manager: Build, Behaviour and Rebuild Guide

**Written:** 11 November 2026
**Machine:** Lenovo laptop, Omarchy 4.5.0-3 (Arch-based), Hyprland 0.56.2 (Lua config), Quickshell bar, Singapore timezone
**Purpose:** Record what was built, how it works, and every step needed to rebuild it from scratch if the machine is lost or reinstalled.

The older, Pop!_OS-era notes are in `personal-cloudflare-warp-handover.md`, kept locally and not in this repo (handover files are gitignored). This document supersedes it for the Omarchy machine.

All working source files are copied into `omarchy-cloudflare-manager-files/` next to this document. When rebuilding, copy from there instead of retyping. That folder deliberately contains **no secrets**.

---

## 1. What the system does

One interface switches between two Cloudflare tunnels, with strict mutual exclusion:

| Choice | Tunnel | Mechanism |
|---|---|---|
| Personal WARP | Personal Cloudflare WARP | `wgcf` profile run by WireGuard (`wg-quick`), interface `wgcf-personal` |
| Fireflies WARP | Fireflies Zero Trust (organisation `firefliesai`) | Official Cloudflare WARP client (`warp-cli`, daemon `warp-svc`) |
| Off | none | both disconnected |

Three front ends share one controller:

1. A bar icon with a dropdown, in the Omarchy Quickshell top bar (right section).
2. A standalone GTK4/libadwaita window, themed to match Omarchy, opened with `SUPER + ALT + C`.
3. The command line, `cloudflare-manager`.

Personal WARP starts automatically at boot. Fireflies WARP does not, and the `warp-svc` daemon is deliberately **not** enabled at boot. The manager starts the daemon on demand.

A second, unrelated bar widget, `local.power-menu`, is also documented here. It adds a power button that opens Omarchy's System menu (lock, suspend, hibernate, logout, reboot, shutdown). It was added in the same session.

---

## 2. Architecture

```
 bar dropdown (Quickshell QML)   GTK window (Python)   terminal
              \                        |                  /
               +-----> ~/.local/bin/cloudflare-manager <--+     (controller, user-level, Python)
                              |                |
              warp-cli (user) |                | pkexec
                              v                v
                    Fireflies WARP      /usr/local/libexec/cloudflare-manager-privileged   (root-owned helper)
                    (warp-svc daemon)         |-- wg-quick up/down wgcf-personal
                                              `-- systemctl start warp-svc.service
```

Design rules that must be preserved:

- **Front ends never touch a tunnel directly.** They call the controller only. This keeps mutual exclusion in one place.
- **The controller refuses to act on an unknown state**, except where the daemon being stopped proves Fireflies is off (section 5.1).
- **Root access is narrow.** The helper is a root-owned script with a fixed list of subcommands, reached through `pkexec`. No custom Polkit rule exists; the normal Polkit agent (`hyprpolkitagent`) shows a password prompt.
- **A per-user lock file** (`/run/user/<uid>/cloudflare-manager.lock`) serialises switching actions. Status reads do not take the lock.

---

## 3. File inventory

| Path on the machine | Owner | Copy in this repo (under `omarchy-cloudflare-manager-files/`) |
|---|---|---|
| `~/.local/bin/cloudflare-manager` | user, `755` | `cloudflare-manager` |
| `~/.local/bin/cloudflare-manager-gui` | user, `755` | `cloudflare-manager-gui` |
| `/usr/local/libexec/cloudflare-manager-privileged` | **root:root, `755`** | `cloudflare-manager-privileged` |
| `/etc/wireguard/wgcf-personal.conf` | **root:root, `600`** | **not stored** (contains a private key; regenerate, section 4.4) |
| `~/.config/omarchy/plugins/local.cloudflare-manager/` (`BarWidget.qml`, `manifest.json`) | user | `plugins/local.cloudflare-manager/` |
| `~/.config/omarchy/plugins/local.power-menu/` (`BarWidget.qml`, `manifest.json`) | user | `plugins/local.power-menu/` |
| `~/.config/omarchy/shell.json` (bar layout) | user | `shell-json-right-section.txt` (the required right-section order) |
| `~/.config/hypr/bindings.lua` (one appended bind) | user | `hyprland-bindings-snippet.lua` |

---

## 4. Rebuild from scratch

Run these in order on a fresh Omarchy install. Steps that need root say so; an agent cannot run them unattended, so ask the user to run them with `! <command>` in the Claude Code prompt.

### 4.1 Packages

```bash
yay -S cloudflare-warp-bin                     # official WARP client (AUR); was 2026.8.2115.0-1
sudo pacman -S --needed wgcf wireguard-tools   # official repo; use pacman so updates come through the system
```

Packages were installed this way on 2026-11-29. Do not hand-copy a `wgcf` binary; `pacman -S wgcf` is the supported source.

Required tools used by the controller: `wg`, `warp-cli`, `systemctl`, `pkexec`. The Polkit agent `hyprpolkitagent` must be running (it is by default on Omarchy).

### 4.2 Fireflies Zero Trust enrolment

1. Start the daemon once: `sudo systemctl start warp-svc`
2. Accept the terms and enrol into the organisation. The organisation is a positional argument (verified 2026-11-29, client 2026.8.2115.0):
   ```
   warp-cli --accept-tos registration new firefliesai
   ```
   Expected output: `Successfully enrolled team, but no further action required.` It prints a Zero Trust URL (`https://firefliesai.cloudflareaccess.com/warp`); open it in a browser only if prompted to log in. Verify with `warp-cli --accept-tos registration show`, which should report `Account type: Team`. Without `--accept-tos` or a TTY, every `warp-cli` command fails. See section 6.8.
3. Verify: `warp-cli connect`, then `warp-cli status` should print `Status update: Connected`.
4. **Do not change the managed mode, DNS or organisation settings.** They are pushed by the organisation.
5. **Keep the daemon disabled at boot** (it is by default after install): `systemctl is-enabled warp-svc` should print `disabled`. Do not enable it unless the user asks. The manager starts it on demand.
6. Disconnect again when done: `warp-cli disconnect`.

### 4.3 Install the controller and helper

```bash
R=~/Documents/GitHub/agent-knowledge-base/omarchy-cloudflare-manager-files
install -D -m 755 $R/cloudflare-manager      ~/.local/bin/cloudflare-manager
install -D -m 755 $R/cloudflare-manager-gui  ~/.local/bin/cloudflare-manager-gui
# root steps, user must run them. /usr/local/libexec does not exist on a fresh install:
sudo mkdir -p /usr/local/libexec
sudo install -o root -g root -m 755 $R/cloudflare-manager-privileged /usr/local/libexec/cloudflare-manager-privileged
```

The helper must be root-owned and not writable by the user, otherwise `pkexec` becomes a privilege-escalation hole. Check: `ls -l /usr/local/libexec/cloudflare-manager-privileged` must show `root root` and `-rwxr-xr-x`.

### 4.4 Personal WARP profile (wgcf)

The profile holds a private key, so it is never stored in this repo. Regenerate it:

```bash
mkdir -p ~/wgcf && cd ~/wgcf
wgcf register --accept-tos
wgcf generate                       # writes wgcf-profile.conf
chmod 600 wgcf-account.toml         # account file holds keys too
```

`wgcf register` creates a new personal Cloudflare WARP account. Do not run it twice on the same machine unless you intend a new account.

Edit `wgcf-profile.conf` so the `[Interface]` section has these lines (the DNS lines go through `resolvectl` instead of overwriting `/etc/resolv.conf`):

```ini
# remove any "DNS = ..." line from [Interface], then add:
PostUp = resolvectl dns %i 1.1.1.1 1.0.0.1
PostUp = resolvectl domain %i ~.
PreDown = resolvectl revert %i
```

The `[Peer]` section keeps `AllowedIPs = 0.0.0.0/0, ::/0` (full tunnel). Install it root-only (root step):

```bash
sudo install -o root -g root -m 600 ~/wgcf/wgcf-profile.conf /etc/wireguard/wgcf-personal.conf
```

The interface name `wgcf-personal` comes from the file name and is hard-coded in the controller and helper. The helper refuses to run unless the profile is `root:root` with mode `600`.

Test it (root step, because `wg-quick` needs root): `sudo wg-quick up wgcf-personal`, then `curl -s https://www.cloudflare.com/cdn-cgi/trace | grep -E '^(warp|loc)='` should show `warp=on`. Then `sudo wg-quick down wgcf-personal`.

### 4.5 Personal WARP at boot (root step)

```bash
sudo systemctl enable wg-quick@wgcf-personal.service
```

This is the **only** thing that auto-starts a tunnel. Because `warp-svc` is disabled at boot, the two tunnels cannot overlap after a reboot. To undo: `sudo systemctl disable wg-quick@wgcf-personal.service`.

Note: the controller's Off and switch-to-Fireflies actions run `wg-quick down` through the helper, which leaves the systemd unit showing `active (exited)`. That is harmless; the unit starts fresh on the next boot.

### 4.6 Bar plugins

```bash
R=~/Documents/GitHub/agent-knowledge-base/omarchy-cloudflare-manager-files
mkdir -p ~/.config/omarchy/plugins
cp -r $R/plugins/local.cloudflare-manager ~/.config/omarchy/plugins/
cp -r $R/plugins/local.power-menu         ~/.config/omarchy/plugins/
omarchy plugin validate ~/.config/omarchy/plugins/local.cloudflare-manager
omarchy plugin validate ~/.config/omarchy/plugins/local.power-menu
```

Then add both widgets to the right section of `~/.config/omarchy/shell.json` in the order given in `shell-json-right-section.txt`: cloud **before** `omarchy.power`, power-menu **last**. Back up `shell.json` first; Omarchy rewrites it. Edit it with a JSON-aware tool (for example `python3` with `json`), not `sed`.

**Then restart the shell once:** `omarchy restart shell`. See section 6.1 for why. Restarting only redraws the bar; it does not affect tunnels.

### 4.7 Hyprland shortcut

Append the contents of `hyprland-bindings-snippet.lua` to `~/.config/hypr/bindings.lua`. Hyprland 0.56 uses a Lua config; the file uses the `o.bind(...)` helper. The key `SUPER + ALT + C` was checked as free (the other `C` binds use `SUPER`, `SUPER+SHIFT`, `SUPER+CTRL`, and `SUPER+CTRL+ALT`). Verify with `hyprctl configerrors` (empty) and `hyprctl binds -j`.

### 4.8 Verify the whole thing

Prerequisite: the WARP Terms of Service must be accepted (section 6.8), or Fireflies reports `unknown` and switching fails.

```bash
cloudflare-manager status --json      # state should be personal (after boot), conflict false
cloudflare-manager connect fireflies  # starts warp-svc if needed; password prompt expected
cloudflare-manager connect personal
cloudflare-manager disconnect
cloudflare-manager connect personal   # leave on Personal, the boot default
```

Then take a screenshot of the right end of the bar (`grim`), confirm the cloud icon is present and the power button is the last icon, click the cloud to confirm the dropdown, and press `SUPER + ALT + C` for the window.

---

## 5. How each part works

### 5.1 Controller: `cloudflare-manager` (Python 3)

Commands: `status [--json]`, `connect personal`, `connect fireflies`, `disconnect`. Other input exits 2 with usage.

State detection:

- Personal: `wg show interfaces` contains `wgcf-personal`.
- Fireflies: `warp-cli status` output contains `Status update: Connected` or `Status update: Disconnected`.
- **Daemon stopped:** if `warp-cli status` fails *and* `systemctl is-active warp-svc.service` is `inactive` or `failed`, Fireflies is reported as known-disconnected (detail `WARP service is not running`). Any other failure stays `unknown`. This rule exists because the daemon is disabled at boot; without it every reboot left the state `unknown` and the controller refused to switch.
- Overall state is `personal`, `fireflies`, `conflict` (both up), `unknown`, or `disconnected`.

Switching, under the lock:

1. Validate the action and require a known state.
2. Bring the other tunnel down, then the target up. For Fireflies, `ensure_warp_service()` runs first: if the service is inactive it calls `pkexec <helper> warp-start`, then polls `warp-cli status` until the socket answers (up to 35 seconds).
3. After each step it waits for the expected state (35 s timeout, 1 s poll).
4. On failure it rolls back to disconnected and appends rollback notes to the error.
5. Already-connected requests are idempotent.

The controller checks that the WireGuard interface exists, not the handshake. That was an intentional stopping point.

### 5.2 Privileged helper: `cloudflare-manager-privileged` (bash, root)

Runs only via `pkexec`; it exits unless `EUID` is 0 and `PKEXEC_UID` is a non-root number. Subcommands:

- `check`: verifies the helper and the profile permissions.
- `up` / `down`: `wg-quick up|down wgcf-personal` after verifying the profile is `0:600`. For `up`, if `warp-svc` is **active** it must report `Status update: Disconnected` (queried as the calling user with `runuser`), otherwise it refuses. If `warp-svc` is **not** active there is no Fireflies tunnel, so `up` proceeds.
- `warp-start`: `systemctl start warp-svc.service`. Fixed command, no arguments.
- anything else exits 2 with usage.

### 5.3 GTK window: `cloudflare-manager-gui` (Python, GTK4, libadwaita 1.10)

Application ID `com.omarchy.CloudflareManager`. Three buttons (Personal WARP, Fireflies WARP, Off), a state heading, a detail line, a WARP-service line and a message line. It calls the controller only.

Behaviours that were fixed and must not regress:

- **No flicker.** An earlier version disabled all buttons on every 3-second poll, which flashed the window. Now background polls are silent (no busy state, no message, labels rewritten only when the text changes). Only a user action sets the busy state, and a poll that finishes during an action is discarded. One poll timer only, guarded so a second activation cannot stack another.
- **Adaptive layout.** Content sits in a `ScrolledWindow` (vertical scroll, never horizontal) inside an `Adw.Clamp` (max 480 px). Labels wrap. The window minimum is 240×160, default 420×500. `Adw.Breakpoint`s tighten margins and button heights below 360 px wide and below 560 px and 380 px tall. The earlier fixed layout needed at least 480 px of height and clipped its lower rows.
- **Omarchy theming.** Colours come from `~/.local/state/omarchy/current/theme/colors.toml` (`accent`, `background`, `foreground`, `muted`, `selection`, `red`, and so on), with the Omarchy default theme as fallback. Font is JetBrainsMono Nerd Font. Corners use Hyprland's `decoration:rounding` (read with `hyprctl getoption`; 0 by default, so sharp). Buttons are bordered and left-aligned with a glyph, the active connection gets the accent border and a selected fill. The theme file's resolved path and mtime are checked every poll, so a theme switch re-skins the window without a restart.

### 5.4 Bar dropdown: `plugins/local.cloudflare-manager/`

`manifest.json` declares kind `bar-widget` with `entryPoints.barWidget = "BarWidget.qml"`. `BarWidget.qml` has a `Panel` root (from `qs.Ui`) with a `BarIconButton` (nf-fa-cloud, ``) and a `KeyboardPanel` anchored to it, the same structure as Omarchy's own `omarchy.power` panel (`/usr/share/omarchy/shell/plugins/panels/power/Panel.qml` is the reference).

- Status poll: `cloudflare-manager status --json` every 5 seconds, and on open. Skipped while an action runs.
- Dropdown: hero (cloud, "Cloudflare", status line), a "Connection" section header, three bordered buttons (Personal, Fireflies, Off), and an error/progress line. Arrow keys and Enter work, Esc closes, middle-click on the icon refreshes. Buttons are disabled during a switch.
- The icon is highlighted (`active`) while either tunnel is connected.
- Switching spawns `cloudflare-manager connect <x>` or `disconnect` through a Quickshell `Process`; stderr is shown on failure.
- It sets `implicitWidth/implicitHeight` from the button. **This matters:** without it the slot has zero size and the icon silently disappears.
- IPC target `local.cloudflare-manager`: `omarchy-shell shell toggle local.cloudflare-manager` opens the dropdown (useful for testing and for binding a key to it).

### 5.5 Power button: `plugins/local.power-menu/`

A `BarWidget` with a `BarIconButton` (nf-fa-power_off, ``). Click runs `omarchy-shell shell toggle omarchy.menu '{"menu":"system"}'`, which is Omarchy's System menu (the same menu `SUPER + ESCAPE` opens). The list is not hard-coded, so it tracks whatever Omarchy offers.

This widget exists because the user remembered a power button with a restart/shutdown dropdown on the right of the bar. Upstream Omarchy 4.5 does not ship one as a bar widget (its default right section is only `tray, keyboard-layout, agents, bluetooth, network, audio, monitor, power`, and `omarchy.power` is battery information). The System menu is the closest real feature.

---

## 6. Gotchas and root causes found (read before debugging)

### 6.1 Quickshell caches plugin files and directory listings

- Quickshell lists a plugin directory **once at startup**. A *new* file name added to a plugin directory afterwards fails to load with `Plugin widget <id> failed: ... File name case mismatch`. Reusing an existing file name works. That is why the dropdown lives in `BarWidget.qml` and not in a new `Panel.qml`.
- A plugin reload (`omarchy-shell shell rescanPlugins`, or the automatic reload on file change) can keep serving a stale compiled version of an edited file. **After any QML edit, run `omarchy restart shell`**, then screenshot the bar to confirm.
- `console.warn` and `console.info` from plugin QML do not reliably appear in `journalctl`. Use `qs log -p /usr/share/omarchy/shell -t 3000 | grep ...` for the live Quickshell log, and a screenshot (`grim -g "x,y wxh" file.png`, then view it) to see what actually rendered. An earlier session wrongly concluded the widget was not loading because the journal showed nothing, while the icon was visibly on the bar.
- Useful log lines: `Plugin widget <id> failed: ...` means a component load error.

### 6.2 After a reboot the manager reported `unknown` and refused to switch

Cause: `warp-svc` is disabled at boot, so after reboot `warp-cli status` fails ("Unable to connect to the CloudflareWARP daemon"). The old controller read that as `unknown`, and a second, earlier check in `perform_action` also blocked with "Start it manually first". Fix, which is now in the code: daemon-stopped counts as Fireflies disconnected (section 5.1), the early block was removed, and `ensure_warp_service()` starts the daemon through the helper's `warp-start`. The helper also had to be updated so `up` works while the daemon is off. **If you edit the controller, search the whole file for every copy of any check you change.** The first attempt fixed one copy and missed another.

### 6.3 The helper is root-owned

Changes to `/usr/local/libexec/cloudflare-manager-privileged` need `sudo install`. An agent running in auto mode may be blocked from overwriting root-owned files; ask the user to run the `install` command themselves. After editing a copy of the helper, `bash -n <file>` for syntax and compare with `diff -q` after install.

### 6.4 Do not leave the tunnel in a surprising state during UI work

Fireflies can be dropped by the daemon itself (it once went `Disconnected, Reason: Settings Changed` with a `SetAlwaysOn(false)` request in the `warp-svc` log; the cause was never identified, and the controller's lock file showed no switching action at that time). Before UI testing, read `cloudflare-manager status --json` and avoid connect/disconnect unless that is the thing being tested. Restore the user's previous state afterwards (the current intended resting state is Personal).

### 6.5 Hyprland dispatching from scripts uses Lua

Hyprland 0.56 here is configured in Lua, so `hyprctl dispatch` takes Lua, for example:

```bash
hyprctl dispatch 'hl.dsp.window.float({ action = "on", window = "address:0x..." })'
hyprctl dispatch 'hl.dsp.window.resize({ x = 300, y = 400, window = "address:0x..." })'
```

Old-style `hyprctl dispatch resizewindowpixel exact 300 300,...` fails with a Lua syntax error. Useful for testing adaptive layouts: float a window, resize it, capture it with `grim`.

### 6.6 GTK testing without disturbing the user's open window

The app has a fixed application ID, so a second process just forwards to the user's open instance and exits. For tests, set `app.set_flags(Gio.ApplicationFlags.NON_UNIQUE)` before `run()`. Do not `pkill -f` the app by name from the same shell: the pattern also matches the shell running the command.

### 6.7 Dark-theme screenshots

Exporting a GTK widget to PNG through `Gsk` loses light text on transparent backgrounds and looks like "missing fonts". Capture the real compositor output with `grim -g "<x>,<y> <w>x<h>"` using the window's `at` and `size` from `hyprctl clients -j`.

---

### 6.8 WARP Terms of Service gate (fresh install stops here)

Symptom: `cloudflare-manager status` shows `state: unknown`, `Fireflies WARP : DISCONNECTED`, and this detail:

```
Please accept the WARP Terms of Service by running this command in a TTY or by passing the --accept-tos flag.
```

Every bare `warp-cli` call fails the same way, including `warp-cli status`. The controller calls `warp-cli` without `--accept-tos`, so it cannot read Fireflies state and refuses to switch. Passing `--accept-tos` to `registration new` alone did not fix it.

Fix, once per machine (after enrolment in 4.2):

```bash
printf 'y\n' | script -qc 'warp-cli registration show' /dev/null
warp-cli status                      # must now run without the flag; expect Status update: Disconnected
cloudflare-manager status            # Fireflies should now show DISCONNECTED, not unknown
```

### 6.9 Other fresh-install gotchas (2026-11-29)

- `install: cannot create regular file '/usr/local/libexec/...': No such file or directory`: run `sudo mkdir -p /usr/local/libexec` first (step 4.3).
- `sudo /usr/local/libexec/cloudflare-manager-privileged check` prints `Expected a non-root Polkit caller.` This is correct. The helper only runs through `pkexec`. Test through `cloudflare-manager` instead.
- `ls -l /etc/wireguard/wgcf-personal.conf` as the user returns `Permission denied` because the file is `root:root 600`. Inspect it with `sudo ls -l`.
- `sudo wg-quick up wgcf-personal` ends with `ls` output and a non-zero exit when the test is chained with `&&`. Run the three commands on separate lines.
- Verified working end state: `cloudflare-manager connect personal` gives `Active connection : PERSONAL`, and `curl -s https://www.cloudflare.com/cdn-cgi/trace` shows `warp=on`.

## 7. Operating notes for the next agent

- Current intended state: Personal WARP connected and set to start at boot; Fireflies disconnected; `warp-svc` disabled and inactive until Fireflies is chosen.
- Fireflies internal connectivity was verified earlier (a Redis hostname and port were reachable through the tunnel). Cloudflare's public trace shows `warp=off` while Fireflies is connected, because the organisation profile only routes specific internal ranges through the tunnel (split-tunnel include list). Trust `warp-cli status`, not the public trace, for Fireflies.
- Verification commands:
  - `cloudflare-manager status --json`
  - `systemctl is-enabled warp-svc wg-quick@wgcf-personal`
  - `curl -s https://www.cloudflare.com/cdn-cgi/trace | grep -E '^(warp|loc)='` (expect `warp=on` on Personal)
  - `resolvectl status wgcf-personal | grep -E 'DNS Servers|Default Route'` (expect `1.1.1.1 1.0.0.1` and `yes`)
  - `qs log -p /usr/share/omarchy/shell -t 3000 | grep -i -E 'Plugin widget|cloudflare'`
- Communication preferences recorded from the user: practical and direct, copy-paste-ready commands, verify rather than claim success, no Waybar suggestions, do not address the user by name.
- Do not enable `warp-svc` at boot unless the user asks.
- The WireGuard profile and the `wgcf` account files hold private keys. Never commit them here.

## 8. Known limits and possible follow-ups

- The controller checks interface presence, not a WireGuard handshake or live connectivity.
- A Polkit password prompt appears when Personal is started or stopped from a switch, and when the daemon is started after a reboot.
- `SUPER + ALT + C` opens the GTK window. It could instead be bound to the dropdown with `omarchy-shell shell toggle local.cloudflare-manager`.
- The bar dropdown and the GTK window each have their own status polling (5 s and 3 s). Both are cheap (about 40 ms per call) and take no lock.
