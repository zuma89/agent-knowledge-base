# Technical Handover: Personal Cloudflare WARP on Pop!_OS

**Purpose:** Maintain a separate Personal Cloudflare WARP connection alongside an existing Cloudflare Zero Trust connection used for Fireflies.

**Platform:** Pop!_OS 24.04 LTS  
**Cloudflare WARP client:** `cloudflare-warp` 2026.8.2115.0  
**Personal WARP method:** `wgcf` + WireGuard  
**GUI:** Python Tkinter  
**Last known working connection setup:** November 6, 2026

---

## 1. Architecture and design

There are two independent Cloudflare connections on this machine.

| Connection | Purpose | Implementation |
|---|---|---|
| Personal WARP | Consumer Cloudflare WARP | wgcf-generated WireGuard profile |
| Fireflies Zero Trust | Access to Fireflies private network | Official Cloudflare WARP client |

The official Cloudflare client is already registered with the Fireflies organization (`firefliesai`).

The user does not have administrator access to that organization. Preserving the existing Zero Trust registration is critical.

**Important design decision:** Do not attempt to register both accounts inside the official Cloudflare client. Instead, use the official client for Fireflies and WireGuard for Personal WARP.

Only one connection should be active at a time.

### Connection switching

- Personal WARP: disconnect the official Cloudflare client, then bring up the personal WireGuard interface.
- Fireflies: bring down the personal WireGuard interface, then reconnect the official Cloudflare client.

This arrangement has been tested successfully.

---

## 2. Installed components

- Pop!_OS 24.04 LTS
- Official Cloudflare WARP client
- `wgcf`
- WireGuard (`wg-quick`)
- Python 3
- Tkinter
- PolicyKit (`pkexec`)

The official Cloudflare service is:

```bash
warp-svc
```

Check its status:

```bash
systemctl status warp-svc
```

Check the official client:

```bash
warp-cli status
```

Check WireGuard:

```bash
sudo wg show
```

---

## 3. Personal WARP configuration

The personal account was registered using `wgcf`.

Configuration files:

```text
~/.config/wgcf-personal/
├── wgcf-account.toml
└── wgcf-profile.conf
```

The installed WireGuard configuration is:

```text
/etc/wireguard/wgcf-personal.conf
```

WireGuard interface:

```text
wgcf-personal
```

File permissions were set to protect private credentials:

```bash
chmod 600 ~/.config/wgcf-personal/wgcf-account.toml
chmod 600 ~/.config/wgcf-personal/wgcf-profile.conf
sudo chmod 600 /etc/wireguard/wgcf-personal.conf
```

**Security warning:** These files contain account credentials and/or private WireGuard key material. Never paste their contents into a support conversation, public issue, or another agent.

---

## 4. Working connection-switching scripts

Two shell scripts were created and tested successfully.

### 4.1 Personal WARP

Location:

```text
~/.local/bin/warp-personal
```

Its responsibilities:

1. Check whether `wgcf-personal` is already active.
2. Disconnect the official Cloudflare client using:

   ```bash
   warp-cli disconnect
   ```

3. Wait for the official client to reach `Disconnected`.
4. Start the personal WireGuard interface:

   ```bash
   sudo wg-quick up wgcf-personal
   ```

5. Verify the connection using Cloudflare's trace endpoint.
6. Confirm that the returned trace contains:

   ```text
   warp=on
   ```

   or:

   ```text
   warp=plus
   ```

Run:

```bash
~/.local/bin/warp-personal
```

### 4.2 Fireflies Zero Trust

Location:

```text
~/.local/bin/warp-fireflies
```

Its responsibilities:

1. Check whether `wgcf-personal` is active.
2. Stop the personal WireGuard interface if necessary:

   ```bash
   sudo wg-quick down wgcf-personal
   ```

3. Reconnect the official Cloudflare client:

   ```bash
   warp-cli connect
   ```

4. Wait up to 20 seconds for:

   ```text
   Status update: Connected
   ```

Run:

```bash
~/.local/bin/warp-fireflies
```

Both scripts have been tested and worked.

**Do not replace these scripts unnecessarily.** If a Cloudflare update breaks connectivity, investigate the failing component before changing the switching logic.

---

## 5. Personal WARP GUI

A Tkinter desktop application was created:

```text
~/.local/bin/personal-warp-gui.py
```

It provides:

- Connect button
- Disconnect button
- Connection status
- Activity log
- Automatic status refresh every three seconds

### GUI connection behavior

Connect:

1. Disconnect the official Cloudflare client.
2. Wait for its disconnection.
3. Request authorization through `pkexec`.
4. Execute:

   ```bash
   /usr/bin/wg-quick up wgcf-personal
   ```

5. Verify connectivity using Cloudflare's trace endpoint.

Disconnect:

```bash
/usr/bin/wg-quick down wgcf-personal
```

The GUI uses `pkexec` so the user can authorize privileged WireGuard operations without launching the entire Python GUI as root.

Check that PolicyKit is available:

```bash
which pkexec
```

Launch the GUI manually:

```bash
python3 ~/.local/bin/personal-warp-gui.py
```

---

## 6. Desktop launcher and icon

Desktop entry:

```text
~/.local/share/applications/personal-warp-gui.desktop
```

Current intended content:

```ini
[Desktop Entry]
Version=1.0
Type=Application
Name=Personal Cloudflare WARP
Comment=Connect and disconnect personal Cloudflare WARP
Exec=/usr/bin/python3 /home/hilaryho/.local/bin/personal-warp-gui.py
Icon=/home/hilaryho/.local/share/icons/personal-warp.png
Terminal=false
Categories=Network;
StartupNotify=true
StartupWMClass=Tk
```

Icon:

```text
~/.local/share/icons/personal-warp.png
```

The icon is a custom 512 × 512 image.

The application appears in the application launcher and its icon displays correctly there.

### Dock icon issue — unresolved

The dock does not consistently associate the running Tkinter window with the desktop launcher.

The following was observed using:

```bash
xprop WM_CLASS
```

Output:

```text
WM_CLASS(STRING) = "tk", "Tk"
```

The current desktop entry uses:

```ini
StartupWMClass=Tk
```

This is a tentative matching configuration and still needs dock verification.

### Important failed experiments

Two attempted Python changes caused the GUI to fail to start.

**Do not reintroduce either of these:**

```python
root.wm_class("PersonalWarp", "PersonalWarp")
```

Error:

```text
AttributeError: '_tkinter.tkapp' object has no attribute 'wm_class'
```

Or:

```python
root.tk.call("wm", "class", root._w, "PersonalWarp")
```

Error:

```text
_tkinter.TclError: bad option "class"
```

The installed Tk version does not expose `wm class` as a supported command.

The safe Python startup code is:

```python
root = tk.Tk()

app = PersonalWarpApp(root)
root.mainloop()
```

**Do not sacrifice working GUI functionality to fix dock icon association.** Investigate the actual Tk version, desktop environment, window properties, and launcher matching before attempting another modification.

---

## 7. Verification commands

### Check Personal WARP

```bash
sudo wg show wgcf-personal
```

Check the interface:

```bash
ip link show wgcf-personal
```

Check Cloudflare connectivity:

```bash
curl -s https://www.cloudflare.com/cdn-cgi/trace | grep -E '^(warp|ip|loc)='
```

Expected:

```text
warp=on
```

or:

```text
warp=plus
```

### Check Fireflies Zero Trust

```bash
warp-cli status
```

Expected:

```text
Connected
```

Test the required internal Fireflies service or private network resource.

### Check that both connections are not active together

```bash
sudo wg show
warp-cli status
```

Ensure that the personal WireGuard interface is down when using Fireflies Zero Trust, and that the official client is disconnected when using Personal WARP.

---

## 8. Troubleshooting after Cloudflare updates

If a Cloudflare client update, wgcf change, WireGuard update, or Pop!_OS upgrade breaks the setup, diagnose in this order.

### A. Check official Cloudflare client

```bash
warp-cli status
systemctl status warp-svc
warp-cli settings
```

Check whether the Fireflies registration is still intact.

**Never run these commands as a troubleshooting shortcut:**

```bash
warp-cli registration delete
warp-cli registration new
```

They may destroy or replace the existing Fireflies registration.

Do not delete or modify:

```text
/var/lib/cloudflare-warp/
```

unless there is a well-understood and explicitly approved recovery plan.

### B. Check WireGuard

```bash
sudo wg show
ip link show wgcf-personal
```

Check whether the interface exists and whether a recent handshake is present.

If the interface is down, try:

```bash
sudo wg-quick up wgcf-personal
```

If it is already active:

```bash
sudo wg-quick down wgcf-personal
sudo wg-quick up wgcf-personal
```

Do not regenerate the wgcf account or keys unless the existing profile is confirmed invalid.

### C. Check the personal WARP profile

Check file existence and permissions:

```bash
ls -l ~/.config/wgcf-personal/
sudo ls -l /etc/wireguard/wgcf-personal.conf
```

Do not share the profile contents because they contain private keys.

If wgcf changes its output format, compare the generated configuration structure with the existing profile before replacing anything.

Back up the current working configuration before making changes.

### D. Check DNS and routing

```bash
ip route
ip rule
resolvectl status
```

Check connectivity:

```bash
curl -v https://www.cloudflare.com/cdn-cgi/trace
```

A successful WireGuard handshake does not necessarily mean DNS and routing are working.

### E. Check GUI failures

Run the GUI directly:

```bash
python3 ~/.local/bin/personal-warp-gui.py
```

Inspect the full traceback.

Check Tkinter:

```bash
python3 -c 'import tkinter as tk; print(tk.TkVersion)'
```

Check PolicyKit:

```bash
which pkexec
```

Do not make changes to the GUI based on assumptions. Obtain the traceback first.

---

## 9. Backup and recovery recommendations

Before modifying anything, back up:

```bash
mkdir -p ~/warp-backup

cp -a ~/.local/bin/warp-personal ~/warp-backup/
cp -a ~/.local/bin/warp-fireflies ~/warp-backup/
cp -a ~/.local/bin/personal-warp-gui.py ~/warp-backup/
cp -a ~/.local/share/applications/personal-warp-gui.desktop ~/warp-backup/
cp -a ~/.local/share/icons/personal-warp.png ~/warp-backup/
```

Back up the WireGuard profile securely:

```bash
sudo cp -a /etc/wireguard/wgcf-personal.conf \
  /root/wgcf-personal.conf.backup
```

Keep the backup private and restrict its permissions.

Never upload private keys or account credentials to a public repository.

---

## 10. Rules for the next troubleshooting agent

When taking over this setup:

1. Preserve the Fireflies Zero Trust registration.
2. Preserve the existing personal wgcf account and WireGuard private keys.
3. Keep the one-active-tunnel-at-a-time design.
4. Inspect the existing scripts before rewriting them.
5. Ask for actual command output and tracebacks before proposing changes.
6. Back up working files before modifying them.
7. Change one component at a time.
8. Test both Personal WARP and Fireflies after any networking changes.
9. Do not modify the GUI's connection logic when investigating a desktop icon issue.
10. Do not assume a newer Cloudflare client version requires a new wgcf registration.

### Current overall status

| Component | Status |
|---|---|
| Personal wgcf registration | Working |
| WireGuard profile | Working |
| Personal WARP connection | Tested successfully |
| Fireflies Zero Trust | Tested successfully |
| `warp-personal` script | Working |
| `warp-fireflies` script | Working |
| Tkinter GUI | Working after removing invalid WM class commands |
| Application launcher | Working |
| Custom application icon | Working in application launcher |
| Dock icon association | Still unresolved |

**Primary objective:** Maintain both Cloudflare connection methods reliably and independently. The dock icon issue is cosmetic and should not take priority over preserving working connectivity.