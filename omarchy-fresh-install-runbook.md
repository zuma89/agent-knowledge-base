# Omarchy Fresh-Install Runbook

**Written:** 29 November 2026
**Reference machine:** Lenovo laptop (i5-8300H, 15 GB RAM, Intel UHD 630 + GTX 1050 Ti), Omarchy 4.5.0-3 (Arch), Hyprland 0.56 (Lua config), Quickshell bar, SATA SSD with LUKS + btrfs root.
**Purpose:** Bring a new Omarchy machine to the same state as the reference machine, in one pass, in the order below.

## How to use this runbook

- Work through the phases in order. Each phase is a block you can paste and run.
- **Phases 1 to 5 run unattended.** They need `sudo` but no browser login. Passwordless sudo was available during the original install session; without it, expect password prompts.
- **Phases 0.2 and 6 need you** (GitHub login, then browser logins and app sign-ins). Both are grouped so the rest does not stall waiting for you.
- Phase 7 verifies the result. Reference sections after it hold the removed-items list, gotchas, file index and history.
- Steps marked **(you)** need a browser login, a password prompt, or your decision.

**Install rule:** on Omarchy, install with `pacman` (official repos) first, then `yay` (AUR). Use a vendor tarball only when neither has it. This keeps updates on `omarchy update` / `yay -Syu`. Homebrew is not used on these machines.

**Secrets:** nothing in this repo holds keys or tokens. The WireGuard profile (`~/wgcf/wgcf-profile.conf`), the wgcf account file (`~/wgcf/wgcf-account.toml`), the 1Password and WARP login sessions, and `~/.kube/config` are never committed. Regenerate or log in on each machine.

**Companion files in this repo:**

- `omarchy-cloudflare-manager.md`: full Cloudflare/WARP rebuild guide. Phase 3 summarises it.
- `omarchy-cloudflare-manager-files/`: controller, GUI, privileged helper, bar plugins, `shell.json` ordering snippet, Hyprland bind snippet.
- `omarchy-fresh-install-files/`: `hypr-personal-snippets.lua` (the Hyprland additions from phase 4, as text) and `plugins/local.nightlight/` (night light bar plugin).

## Contents

| Phase | What | Who |
|---|---|---|
| 0 | Prepare: update the system, install `gh`, log in GitHub over HTTPS, clone this repo | script + **you** (GitHub login) |
| 1 | Install packages and tools | script |
| 2 | Shell setup (`~/.bashrc`) | script |
| 3 | Cloudflare WARP: everything except the Fireflies login | script |
| 4 | Hyprland configuration | script |
| 5 | Bar and plugins | script |
| 6 | Logins and sign-ins: gcloud and Kubernetes, WARP for Fireflies, apps | **you** |
| 7 | Verification | script |
| Reference | Removed items, gotchas, files, open items, history | read |

---

## Phase 0. Prepare

```bash
omarchy update
```

### 0.1 GitHub CLI

```bash
sudo pacman -S --needed github-cli       # gh, GitHub CLI (extra)
gh --version | head -1
```

### 0.2 GitHub login over HTTPS **(you)**

Log in before cloning. Use HTTPS for all repos, work and personal. `gh auth setup-git` makes git use the `gh` token for github.com.

| Account | Use | Can clone `firefliesai` |
|---|---|---|
| `jhho89` | work (`firefliesai` org) | yes |
| `zuma89` | personal | no |

```bash
gh auth login --hostname github.com --git-protocol https   # pick jhho89, authenticate in browser
gh auth login --hostname github.com --git-protocol https   # pick zuma89, authenticate in browser
gh auth setup-git
gh auth status                                            # both accounts: Git operations protocol: https
```

If a login asks to re-authenticate an existing account, say yes. Switch the active account with `gh auth switch -u <account>`. `gh repo clone firefliesai/<repo>` needs `jhho89` active.

Gotchas:

- `gh config set git_protocol https` changes only the global default. Accounts already logged in keep their own protocol, so re-run `gh auth login --git-protocol https` for each one.
- Do not clone over SSH with `gh`. The default key may log in as the wrong account and fail with `ERROR: Repository not found`.

### 0.3 Clone this repo

```bash
gh auth switch -u zuma89
mkdir -p ~/Documents/Github && cd ~/Documents/Github
gh repo clone zuma89/agent-knowledge-base
export KB=~/Documents/Github/agent-knowledge-base
```

No login yet, or `gh` fails? The repo is public, so download it with `curl` (no git or account needed):

```bash
mkdir -p ~/Documents/Github && cd ~/Documents/Github
curl -fsSL https://github.com/zuma89/agent-knowledge-base/archive/refs/heads/main.tar.gz | tar -xz
mv agent-knowledge-base-main agent-knowledge-base     # fails if the directory already exists
export KB=~/Documents/Github/agent-knowledge-base
```

The archive has no `.git` folder, so `git pull` and `git push` do not work in it. To commit later, replace it with the `gh repo clone` version above.

Phases 3 and 5 use `$KB`. If you open a new shell between phases, set it again.

---

## Phase 1. Install packages and tools

### 1.1 pacman and yay

```bash
sudo pacman -S --needed 1password 1password-cli        # Omarchy repo
sudo pacman -S --needed wechat-bin                      # Omarchy repo, Tencent official client
sudo pacman -S --needed kubectl kubectx                 # extra
sudo pacman -S --needed opentofu terragrunt             # extra; terragrunt uses tofu by default
sudo pacman -S --needed vault                           # extra; HashiCorp Vault CLI
sudo pacman -S --needed wgcf wireguard-tools            # Cloudflare WARP (phase 3)
sudo pacman -S --needed postgresql-libs                 # psql client only, no server (extra)
sudo pacman -S --needed valkey                          # provides redis-cli and valkey-cli; no server started (extra)
sudo pacman -S --needed rust                            # rustc, cargo, rustfmt, clippy (extra)
sudo pacman -S --needed caligula                        # TUI for writing disk images (extra)
sudo pacman -S --needed screen                          # terminal multiplexer (extra); check with screen --version

yay -S --needed cloudflare-warp-bin                     # official WARP client, AUR
yay -S --needed moomoo                                  # moomoo desktop, official .deb with pinned sha256
yay -S --needed elasticvue-bin                          # Elasticvue, GUI for Elasticsearch (https://github.com/cars10/elasticvue)
yay -S --needed mongosh-bin                             # MongoDB Shell (CLI), prebuilt binary
yay -S --needed mongodb-compass-bin                     # MongoDB Compass GUI, prebuilt binary (AUR; use -bin, never the source build, see Gotchas)
yay -S --needed openmausbot-bin                         # OpenMausBot, prebuilt (AUR); see 1.1d
```

`mongosh` is not in the official repos. The AUR has `mongosh` (Node.js build), `mongosh-git` and `mongosh-bin`. Use `mongosh-bin`: it is the prebuilt binary, so there is no source build. It depends on `krb5` and also installs a `mongosh-bin-debug` split package. Check with `mongosh --version` (2.14.3 was installed). Connect with `mongosh "<connection string>"`. No MongoDB server runs on this machine; `mongodb-compass-bin` is the GUI client.

`psql` comes from `postgresql-libs`, which ships the client only. Do not install `postgresql` unless a local server is needed. `redis-cli` comes from `valkey`, since Arch dropped the `redis` package. `valkey` ships `redis-cli` and `valkey-cli` and does not enable its service. Check with `redis-cli --version` (valkey-cli 9.1.2 was installed).

`caligula` writes disk images (ISO to USB) and runs as root. It is a raw block writer: pick the target USB stick in the TUI and never the system disk. Check with `caligula --version` (0.5.0 was installed). Run it only when you need it; it is not needed for setup.

`rust` from the official repos includes `rustc` and `cargo`, so `rustup` is not needed. Updates come with `omarchy update` / `sudo pacman -Syu`. Check with `rustc --version` and `cargo --version` (1.99.1 was installed). Do not install a second toolchain through `rustup` alongside it, because the two conflict on `PATH`.

Elasticvue installs `/usr/bin/elasticvue` and `elasticvue.desktop`, so it appears in the app launcher. It has no dependencies and needs no login. Add each Elasticsearch cluster inside the app.

Steam goes through Omarchy, not pacman. It installs the 32-bit GPU drivers that match the machine first, then `steam`. Steam starts at the end; sign in on first run (phase 6).

```bash
omarchy install gaming steam
```

Vault notes: the package creates a `vault` system user and group (UID/GID 960) and a `vault` daemon unit. The unit is not enabled and no server was configured. Point the CLI at a server with `VAULT_ADDR` (for example in `~/.bashrc`) before any command.

Terragrunt uses `tofu` on `PATH` by default (`--tf-path` default, `$TG_TF_PATH` override), so no `terraform` binary is needed.


### 1.1b Claude desktop

Official Claude desktop app, from the Omarchy repo as `claude-desktop`. Omarchy's helper installs it with `omarchy-pkg-add` and then opens the app once.

```bash
omarchy install ai claude      # installs claude-desktop, then launches it
pacman -Q claude-desktop       # check: claude-desktop 6.28899.6-1 or later
```

Sign in on first start (phase 6).

### 1.1c Google Antigravity

Google Antigravity desktop app and its CLI (`agy`), both from the Omarchy repo. Neither is on the AUR or in the official repos.

```bash
sudo pacman -S --needed antigravity antigravity-cli
pacman -Q antigravity antigravity-cli      # expect antigravity 2.37.0-1, antigravity-cli 1.5.21-1 or later
agy --version                              # expect 1.5.21 or later
```

Sign in on first start of the desktop app. `agy` runs in a terminal, so it needs no bind.

### 1.1d OpenMausBot

Local-first chat app for running a team of AI agents. Install the prebuilt AUR package (`-bin`, no source build). Project: https://github.com/milind-soni/OpenMausBot

```bash
yay -S --needed openmausbot-bin
pacman -Q openmausbot-bin                  # expect 0.1.192-1 or later
```

Gotcha: an earlier npm global install (`npm i -g openmausbot`, under the mise Node) puts a second `openmausbot` on `PATH` ahead of the AUR binary. Check with `npm ls -g --depth=0 | grep -i maus` and remove it with `npm uninstall -g openmausbot` before relying on the AUR version.

### 1.2 gcloud CLI and gke-gcloud-auth-plugin

Install both from the official `extra` repo with pacman. Do not use the AUR `google-cloud-cli-lite` (it lacks components). Both packages land in `/usr/bin`, so no `PATH` change is needed.

```bash
sudo pacman -S --needed google-cloud-cli gke-gcloud-auth-plugin
command -v gcloud gke-gcloud-auth-plugin       # /usr/bin/gcloud, /usr/bin/gke-gcloud-auth-plugin
gcloud --version | head -1
```

Do not create `~/.local/bin` symlinks to the SDK. A stale one shadows `/usr/bin` and breaks `kubens` after an upgrade.

### 1.3 CQL shell (ScyllaDB / Cassandra)

`cqlsh` is the CQL client for both ScyllaDB and Apache Cassandra. Install it with uv, not a database server.

```bash
uv tool install cqlsh          # installs ~/.local/share/uv/tools/cqlsh, links ~/.local/bin/cqlsh
cqlsh --version                # expect cqlsh 6.2.2 or later
```

`~/.local/bin` is on `PATH` through `~/.bashrc` (Omarchy `env` line). Connect with `cqlsh <host> <port>`. No server runs on this machine. Update with `uv tool upgrade cqlsh`.

### 1.5 Chinese input (Simplified Pinyin, fcitx5)

Omarchy runs fcitx5 by default (`INPUT_METHOD=fcitx`, `XMODIFIERS=@im=fcitx`, `QT_IM_MODULE=fcitx`). The `pinyin` preset (`/usr/share/omarchy/default/input-methods/presets.json`) uses `fcitx5-chinese-addons` from the official repos. No Hyprland edit is needed.

```bash
omarchy setup input pinyin     # installs fcitx5-chinese-addons if missing, adds the pinyin engine to the live fcitx5 group
```

Switch input with **SUPER + I** (Omarchy default, `omarchy-input-method cycle`). **SUPER + SHIFT + I** cycles back. A lone Shift toggles Pinyin and Latin input (`Shift_L` in `~/.config/fcitx5/config`). Ctrl+Space stays with tmux/Herdr.

Caveat: `omarchy setup input pinyin` writes the live fcitx5 profile (`~/.config/fcitx5/profile`). It does not update `/etc/omarchy/input-method`, which still says `INPUT_METHOD=none`. If the profile resets, rerun the command after login.


### 1.6 nvm and Node.js LTS

nvm manages Node versions per user under `~/.config/nvm`. The install script appends the nvm loader lines to `~/.bashrc`, after the phase 2 block.

```bash
curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.41.0/install.sh | bash
export NVM_DIR="$HOME/.config/nvm"
. "$NVM_DIR/nvm.sh"
nvm install --lts
nvm alias default 'lts/*'
nvm use --lts
node -v                                   # v26.14.0 or later LTS
npm -v                                    # 11.21.3 or later
```

Check the latest release tag before pinning: `git ls-remote --tags --refs https://github.com/nvm-sh/nvm.git | tail -3`. The GitHub API returned 403 on the reference machine, so use `ls-remote`. `/usr/bin/node` from pacman stays on disk; nvm's `node` wins once `~/.bashrc` is loaded. Open a new terminal to confirm `which node` points under `~/.config/nvm`.

### 1.7 Epson L3250 printer driver

The L3250 is handled by the ESCPR driver (`epson-inkjet-printer-escpr`), not `epson-inkjet-printer-escpr2`. Install from the AUR, with CUPS for printing:

```bash
sudo pacman -S --needed cups cups-filters avahi nss-mdns   # extra; printing and network discovery
sudo systemctl enable --now cups avahi-daemon
yay -S --needed epson-inkjet-printer-escpr                 # AUR, ESCPR driver for L3250
pacman -Q epson-inkjet-printer-escpr                       # check: 1.8.6-1 or later
```

Add the printer (you): open `http://localhost:631`, Administration, Add Printer, pick the L3250 on the network, and choose the Epson L3250 driver. Or use the GUI in system settings. Print a test page to confirm.

### 1.8 Touchpad numpad (ASUS NumberPad)

Only for an ASUS laptop whose touchpad has a NumberPad. Check the touchpad name and model first, then decide:

```bash
grep -i -A4 touchpad /proc/bus/input/devices | grep Name=   # ASUS touchpads show "ASUF...", e.g. ASUF1415
cat /sys/class/dmi/id/product_name                          # model, e.g. UX3405CA
```

If the laptop has a NumberPad, install the ASUS numpad driver from the AUR:

```bash
yay -S --needed asus-touchpad-numpad-driver                # AUR; upstream: https://github.com/asus-linux-drivers/asus-touchpad-numpad-driver
```

Toggle the numpad by tapping the top-right corner of the touchpad. Upstream notes the driver was built around specific models (UX433, M433IA). Support for other models is unverified: if the numpad does not appear, check the upstream issues for your model before continuing. The reference machine (Lenovo) has no NumberPad, so skip this section there.

### 1.9 moomoo desktop app: readable font size

The stock launcher leaves moomoo's text small on a 2880x1800 panel at Hyprland scale 1.6. Apply both steps. The first is a launcher entry with a Chromium scale flag for the embedded web panels. The second is moomoo's own font-scale setting (150%), which sizes the Qt widgets.

Step 1 (launcher entry, any time):

```bash
mkdir -p ~/.local/share/applications
sed 's|^Exec=/opt/moomoo/Launch|Exec=/opt/moomoo/Launch --force-device-scale-factor=1.6|' /usr/share/applications/moomoo.desktop > ~/.local/share/applications/moomoo.desktop
update-desktop-database ~/.local/share/applications
```

Step 2 (font scale, **close moomoo first**; the app can overwrite the value while it runs):

```bash
DB="$HOME/Library/Containers/moomoo/2.0/Data/Library/Application Support/Common/AppLocalConfig.db"
cp "$DB" "$DB.bak-fontratio"
sqlite3 "$DB" "UPDATE localConfigTb SET configcontent = CAST('2' AS BLOB) WHERE hex(configid)='465442617365427573696E657373417070466F6E74526174696F';"
```

The stored value `2` is 150%. The other values, decoded from the binary, are `0` = 100% (default), `1` = 120% and `3` = 200%. If the update changes nothing, the row is missing on this machine. Open moomoo's Settings, pick the font-scale option, then retry. Larger sizes may be unavailable on a given screen, and the app clamps the value if so.

Check: open moomoo from the app menu. If the web panels look oversized, remove the flag from the launcher entry. Verification after a restart is still pending on the reference machine.

### 1.10 Quick Share for Omarchy (Android phone transfers)

Sends files between this PC and an Android or Samsung phone through the phone's own **Share → Quick Share**. The phone needs no app. Plugin: [Emanuel4100/omarchy-quickshare](https://github.com/Emanuel4100/omarchy-quickshare). It installs the receiver [quickshare-direct](https://github.com/papshmeare/quickshare-direct) (checksum-verified release package) and adds a bar icon and the `quickshare` command.

```bash
curl -fsSL https://raw.githubusercontent.com/Emanuel4100/omarchy-quickshare/main/install.sh | bash
```

Non-interactive (no prompts for Wi-Fi region or fast mode): `QS_YES=1` before `bash`. The installer asks for sudo (pacman, ufw, Wi-Fi region). It is safe to run again.

What it sets up: `quickshare-direct` (pacman), ufw rule TCP 46257–46258 (if ufw is on), receiver service `quickshare-direct.service` (enabled), Accept/Decline routed through an Omarchy menu, `~/.local/bin/quickshare`, Nautilus right-click → Scripts → Send to phone, the bar icon, and headphone bitrate guard for large transfers.

Fast Wi-Fi transfers stay **off** by default (Bluetooth, a few KB/s). Turn on with `quickshare fast on` (asks for sudo) when needed.

Check: `quickshare doctor` (every ✗ lists the fix). Expected: `Receiving`, `Bluetooth on`, `Bar icon on`. On the phone: Share → Quick Share → pick the PC name, then Accept on the PC. Received files land in `~/Downloads`.

Uninstall: `~/.config/omarchy/plugins/emanuel.quickshare/install.sh --uninstall`.

---

## Phase 2. Shell setup (`~/.bashrc`)

Append this block once, after the Omarchy `source` lines.

```bash
cat >> ~/.bashrc <<'EOF'

# --- fresh-install additions ---
alias k='kubectl'
alias ll='ls -la'                      # all files incl. hidden, long format
source <(kubectl completion bash)
complete -o default -F __start_kubectl k
EOF
```

`kubens` needs `gke-gcloud-auth-plugin`, which phase 1.2 puts in `/usr/bin`, so no `PATH` line is needed. If `kubens` prints `executable gke-gcloud-auth-plugin not found`, the plugin package is missing: `sudo pacman -S gke-gcloud-auth-plugin`. Verify with `kubens | head -3`.

**Known noise:** `source ~/.bashrc` prints `bash: hash: hashing disabled`. Cause: Omarchy's `default/bash/shell` runs `set +h`, and the `mise activate` hook calls `hash -r`. It exits 0 and is harmless. To silence it, define `hash() { :; }` in `~/.bashrc` after the Omarchy source lines. Do not edit `/usr/share/omarchy`.

---

## Phase 3. Cloudflare WARP (Personal + Fireflies, mutually exclusive)

Full detail: `omarchy-cloudflare-manager.md` (its section 4 and sections 6.8 and 6.9 are the fresh-install details). This phase does everything that does not need your browser. The Fireflies login is in phase 6.

Packages (`wgcf`, `wireguard-tools`, `cloudflare-warp-bin`) were installed in phase 1.

```bash
export KB=~/Documents/Github/agent-knowledge-base
R=$KB/omarchy-cloudflare-manager-files

# 1. Privileged helper (root step). /usr/local/libexec is missing on a fresh install.
sudo mkdir -p /usr/local/libexec
sudo install -o root -g root -m 755 $R/cloudflare-manager-privileged /usr/local/libexec/cloudflare-manager-privileged

# 2. User controller and GUI
install -D -m 755 $R/cloudflare-manager ~/.local/bin/cloudflare-manager
install -D -m 755 $R/cloudflare-manager-gui ~/.local/bin/cloudflare-manager-gui

# 3. WARP Terms of Service gate. Required, otherwise the Fireflies state shows "unknown".
printf 'y\n' | script -qc 'warp-cli registration show' /dev/null
warp-cli status                          # now works without --accept-tos
```

`cloudflare-manager-privileged check` prints `Expected a non-root Polkit caller.` when run directly. That is correct.

**Personal profile.** This creates a new Cloudflare WARP account.

```bash
mkdir -p ~/wgcf && cd ~/wgcf
wgcf register --accept-tos
chmod 600 wgcf-account.toml
wgcf generate

# Replace the profile's DNS line with systemd-resolved hooks
sed -i -e '/^DNS = /d' \
  -e '/^\[Interface\]/a PostUp = resolvectl dns %i 1.1.1.1 1.0.0.1\nPostUp = resolvectl domain %i ~.\nPreDown = resolvectl revert %i' \
  wgcf-profile.conf
grep -E '^(DNS|PostUp|PreDown)' wgcf-profile.conf     # expect 2 PostUp lines, 1 PreDown, no DNS

# Install and test (root step)
sudo install -o root -g root -m 600 wgcf-profile.conf /etc/wireguard/wgcf-personal.conf
sudo wg-quick up wgcf-personal
curl -s https://www.cloudflare.com/cdn-cgi/trace | grep -E '^(warp|loc)='     # expect warp=on
sudo wg-quick down wgcf-personal

# Keep Personal off at boot and do not start it now (start it by hand when needed, see 6.2)
sudo systemctl disable wg-quick@wgcf-personal.service
cd ~
```

The `sed` edit does by command what was originally done by hand: delete the `DNS = ...` line in `[Interface]` and add the two `PostUp` lines and the `PreDown` line.

**Intended resting state:** all WARP off, nothing started at boot: Personal (`wg-quick@wgcf-personal`) disabled, Fireflies off, `warp-svc` disabled. Phase 6 finishes it.

Bar plugins `local.cloudflare-manager` and `local.power-menu` are installed in phase 5. The `SUPER + ALT + C` bind is in phase 4.

---

## Phase 4. Hyprland (`~/.config/hypr/`)

Always back up before editing (`cp file file.bak.$(date +%s)`), then `hyprctl reload && hyprctl configerrors`. The personal additions are collected as text in `omarchy-fresh-install-files/hypr-personal-snippets.lua`. Apply them to the matching files below. The snippets use the username `hilaryho` in absolute paths. Change it on a machine with a different user.

### 4.1 Bindings (`bindings.lua`)

- Cloudflare manager: `o.bind("SUPER + ALT + C", "Cloudflare manager", "/home/hilaryho/.local/bin/cloudflare-manager-gui")`.
- `SUPER + W` closes the browser **tab** in Chromium-based, Firefox-based and `brave-origin` windows (sends `CTRL + W`), and closes the window elsewhere. Implemented as `o.rebind("SUPER + W", "Close tab or window", close_browser_tab_or_window)`. Omarchy's default was "Close window". `SUPER + Q` still closes windows. Brave Origin has no browser tag from Omarchy, so the function matches its window class `brave-origin` directly. Omarchy's `browser.lua` tags Chromium-based and Firefox-based browsers, and this rule uses those tags.
- Claude Code on `SUPER + SHIFT + A`, replacing Omarchy's ChatGPT webapp bind. Opens `claude` in the default terminal. Claude Desktop (phase 1.1b) is not bound:
  ```lua
  o.rebind("SUPER + SHIFT + A", "Claude Code", { tui = "claude" })
  ```
- Unbind Omarchy's default YouTube and WhatsApp web app binds, because those apps are removed:
  ```lua
  hl.unbind("SUPER + SHIFT + Y")
  hl.unbind("SUPER + SHIFT + ALT + G")
  ```
  `hl.unbind` removes every bind on that chord, so use it only when no personal bind shares the chord.

### 4.2 Input (`input.lua`): natural scrolling for mouse and touchpad

```lua
hl.config({
  input = {
    natural_scroll = true,
    touchpad = {
      natural_scroll = true,
    },
  },
})
```

### 4.3 Windows (`hyprland.lua`)

- 1Password tiles instead of floating (Omarchy floats it by default):
  ```lua
  o.window("^(1[pP]assword|com\\.onepassword\\.OnePassword)$", { tag = "-floating-window", tile = true })
  ```
### 4.4 Apply and check

```bash
hyprctl reload && hyprctl configerrors                 # configerrors empty
hyprctl getoption input:natural_scroll                 # true
hyprctl getoption input:touchpad:natural_scroll        # true
hyprctl binds -j | grep -i 'Close tab or window'
```

---

## Phase 5. Omarchy bar and plugins

### 5.1 Install the plugins

```bash
export KB=~/Documents/Github/agent-knowledge-base
mkdir -p ~/.config/omarchy/plugins
cp -r $KB/omarchy-cloudflare-manager-files/plugins/local.cloudflare-manager ~/.config/omarchy/plugins/
cp -r $KB/omarchy-cloudflare-manager-files/plugins/local.power-menu ~/.config/omarchy/plugins/
cp -r $KB/omarchy-fresh-install-files/plugins/local.nightlight ~/.config/omarchy/plugins/
omarchy plugin validate local.cloudflare-manager
omarchy plugin validate local.power-menu
omarchy plugin validate local.nightlight
omarchy plugin enable local.nightlight right

omarchy plugin add https://github.com/CostaFot/omarchy-markets.git --enable --yes
omarchy bar move costafot.markets --section left
```

Review third-party plugin code before `--yes`. `omarchy plugin add` runs in the unsandboxed shell. The Markets plugin (`costafot.markets`, https://github.com/CostaFot/omarchy-markets) was reviewed: it calls only CoinGecko, Frankfurter and Yahoo Finance over `urllib`, with no subprocesses.

### 5.2 Target bar layout

Edit with `omarchy bar move <id> --section <left|right|center>` where possible, because it keeps `shell.json` valid. Back up first: `cp ~/.config/omarchy/shell.json ~/.config/omarchy/shell.json.bak-<name>`.

| Section | Order |
|---|---|
| left | `omarchy.menu`, `omarchy.workspaces`, `costafot.markets` |
| right | `omarchy.tray`, `local.nightlight`, `omarchy.keyboard-layout`, `omarchy.agents`, `omarchy.bluetooth`, `omarchy.network`, `omarchy.audio`, `omarchy.monitor`, `local.cloudflare-manager`, `omarchy.power`, `local.power-menu` |
| center | `omarchy.clock` (plus defaults) |
| tray | empty |

The Cloudflare and power-menu ordering rule is: cloud before `omarchy.power`, power menu last. It is in `omarchy-cloudflare-manager.md` section 4.6.

### 5.3 Night light

Built in: `hyprsunset`. `omarchy toggle nightlight` switches between 4000 K and 6500 K, with 6000 K as "off". The `local.nightlight` bar plugin tunes the live temperature with `hyprctl hyprsunset temperature <K>` (Warmer/Cooler ±250 K, Night 4000 K, Day 6500 K). Changes reset when hyprsunset restarts, but the plugin polls every 3 s, remembers the live temperature, and re-applies it (relaunching hyprsunset if needed) after a restart. A fresh hyprsunset boots in identity mode, so without this the icon stayed "on" while the screen was neutral. Plugin QML changes need `omarchy restart shell`; hot reload does not re-instantiate the widget. The permanent schedule lives in `~/.config/hypr/hyprsunset.conf`.

### 5.4 Battery charge limit (80%)

UPower on this machine (ASUS Zenbook 14 UX3405CA, BAT0) reports `ChargeThresholdSupported=false` at boot, so the power panel hides "Charge to only 80%". The kernel does expose `charge_control_end_threshold`. Two pieces fix this:

- `omarchy-fresh-install-files/battery/omarchy-battery-limit.patched`: `omarchy-battery-limit` with a sysfs fallback. Installed over the package file. Lost on every `omarchy` package update, so re-run this step after updates.
- `omarchy-fresh-install-files/battery/battery-charge-limit.service`: boot-time oneshot that waits for the threshold attribute and writes 80. A udev rule does not work, because the attribute appears after the `add` event.

```bash
export KB=~/Documents/Github/agent-knowledge-base
B=$KB/omarchy-fresh-install-files/battery
sudo cp /usr/bin/omarchy-battery-limit /usr/bin/omarchy-battery-limit.orig      # keep the package original
sudo install -o root -g root -m 755 $B/omarchy-battery-limit.patched /usr/bin/omarchy-battery-limit
sudo install -o root -g root -m 644 $B/battery-charge-limit.service /etc/systemd/system/battery-charge-limit.service
sudo systemctl daemon-reload
sudo systemctl enable --now battery-charge-limit.service
```

Sudo must not prompt, because the service and the panel's toggle write `charge_control_end_threshold` through `sudo -n`. Passwordless sudo is enabled for this user.

Check after a reboot: `systemctl is-active battery-charge-limit.service` (active), `cat /sys/class/power_supply/BAT0/charge_control_end_threshold` (`80`), `omarchy-battery-limit status --shell` (`supported 1`, `end 80`).

Note: upstream is tracking the UPower boot race in omacom/omarchy#22635 (comment posted). If that lands, the patch can go.

---

## Phase 6. Logins and sign-ins **(you)**

Do these together once phases 1 to 5 are done. Each needs a browser or an app window.

### 6.1 Google Cloud and Kubernetes

Log in first:

```bash
gcloud auth login                         # browser login as hilary@fireflies.ai
gcloud config set project fireflies-ai    # optional default
```

Clusters on this account:

| Project ID | Cluster | Location | Context name set |
|---|---|---|---|
| `staging-fireflies` | `staging` | us-central1 | `fireflies-ai-staging` (default) |
| `fireflies-ai` | `production` | us-central1 | `fireflies-ai-production` |
| `fireflies-ai-ci-cd` | `cicd` | us-central1 | `fireflies-ai-cicd` |
| `k8s-monitor-lifecycle` | `monitoring` | us-central1 | `fireflies-ai-monitoring-lifecycle` |

Project `fireflies-ai` also lists `cicd` and `monitoring` clusters, and `fireflies-ai-ci-cd` lists `cicd`. The rows above are the ones set up. Check others with `gcloud container clusters list --project <id>`.

Fetch credentials and rename the contexts. Run the whole block; the last line resets the current context:

```bash
gcloud container clusters get-credentials staging --region us-central1 --project staging-fireflies
kubectl config rename-context gke_staging-fireflies_us-central1_staging fireflies-ai-staging

# production uses the DNS endpoint: the IP endpoint is blocked from this network (see warnings)
gcloud container clusters get-credentials production --region us-central1 --project fireflies-ai --dns-endpoint
kubectl config rename-context gke_fireflies-ai_us-central1_production fireflies-ai-production

gcloud container clusters get-credentials monitoring --region us-central1 --project k8s-monitor-lifecycle
kubectl config rename-context gke_k8s-monitor-lifecycle_us-central1_monitoring fireflies-ai-monitoring-lifecycle

gcloud container clusters get-credentials cicd --region us-central1 --project fireflies-ai-ci-cd
kubectl config rename-context gke_fireflies-ai-ci-cd_us-central1_cicd fireflies-ai-cicd

kubectl config use-context fireflies-ai-staging      # always reset: get-credentials switches the current context
```

Warnings:

- `get-credentials` changes the current context. Once it left production current, and the next `kubens` call timed out against it. Check `kubectl config current-context` before any command.
- `fireflies-ai-staging` is a 98-node cluster.
- Production must use `--dns-endpoint`. The IP endpoint (`136.113.252.61`) times out from this network: the Fireflies WARP profile is in include mode for `10.0.0.0/8`, `172.64.128.0/20`, and `2606:4700:cf1::/48` only, so the production IP goes out directly and is blocked. The DNS endpoint (`https://gke-65c29033cc5d48029ae1c28de1e338be9661-964235282027.us-central1.gke.goog`) answers. Re-fetch an existing production context: delete the `fireflies-ai-production` context, its cluster and user entries (`gke_fireflies-ai_us-central1_production`), then run the production steps above. Staging (`34.58.236.231`) and monitoring (`104.198.21.117`) still answer on the IP endpoint.

### 6.2 Cloudflare WARP for Fireflies

```bash
sudo systemctl start warp-svc
warp-cli --accept-tos registration new firefliesai        # browser login
warp-cli --accept-tos registration show                   # Account type: Team
warp-cli connect && warp-cli status                       # expect Status update: Connected
warp-cli disconnect
sudo systemctl is-enabled warp-svc                        # expect disabled (leave it so)
```

Then confirm the resting state (no tunnel up, nothing at boot):

```bash
sudo systemctl stop wg-quick@wgcf-personal                # Personal is off until started by hand
cloudflare-manager status                                 # Active connection : DISCONNECTED
```

To bring Personal up by hand later: `sudo systemctl start wg-quick@wgcf-personal`. To take it down: `sudo systemctl stop wg-quick@wgcf-personal`.

### 6.3 App sign-ins

| App | Action |
|---|---|
| 1Password CLI | `op signin` |
| 1Password | sign in in the app (tiled by the rule in 4.3) |
| Steam | sign in on first start |
| WeChat | log in (`wechat.desktop`) |
| moomoo | log in (`/opt/moomoo/Launch`, `moomoo.desktop`). Desktop client, not OpenD. |

### 6.4 GitHub SSH (optional)

Not needed for `gh` or HTTPS git (phase 0.2). Keep it for SSH host aliases such as `github-work` and `github-zuma`.

Load the SSH key into an agent in the same terminal you run `git` over SSH from. The agent lives only in that terminal, and a shell without it fails with `Permission denied (publickey)`. Enter the key passphrase when `ssh-add` asks; run it in a real terminal, not through a tool that has no TTY.

```bash
eval "$(ssh-agent -s)" && ssh-add ~/.ssh/id_ed25519
ssh -T git@github.com                              # Hi <account>! You've successfully authenticated
```

The key must be registered on the GitHub account that is a member of `firefliesai`. Compare fingerprints: `ssh-keygen -lf ~/.ssh/id_ed25519.pub` against `gh api user/keys` (run with the account active). Switch `gh` to that account with `gh auth switch -h github.com -u <account>`.

---

## Phase 7. Verification

```bash
# packages
pacman -Q 1password 1password-cli wechat-bin kubectl kubectx mongodb-compass-bin steam wgcf wireguard-tools cloudflare-warp-bin moomoo elasticvue-bin mongosh-bin 2>&1
pacman -Q google-cloud-cli gke-gcloud-auth-plugin
pacman -Q epson-inkjet-printer-escpr                # 1.8.6-1 or later
lpstat -p                                           # L3250 listed (after phase 1.7 step)
pacman -Q quickshare-direct                         # 0.1.5-1 or later
quickshare doctor                                   # Quick Share: all ✓ except optional fast Wi-Fi (phase 1.10)
command -v gcloud gke-gcloud-auth-plugin kubectl kubens op cqlsh tofu terragrunt vault mongosh psql redis-cli rustc cargo caligula
cqlsh --version
mongosh --version                               # 2.14.3 or later
psql --version                                  # 18.6 or later
redis-cli --version                             # valkey-cli 9.1.2 or later
rustc --version                                 # 1.99.1 or later
cargo --version                                 # 1.99.1 or later
tofu version | head -1                          # OpenTofu v1.13.1 or later
terragrunt --version | head -1                  # terragrunt 1.1.6 or later
vault version                                   # Vault v2.1.1 or later

# input
busctl --user call org.fcitx.Fcitx5 /controller org.fcitx.Fcitx.Controller1 InputMethodGroupInfo s Default   # includes "keyboard-us" and "pinyin"
omarchy-input-method cycle && fcitx5-remote -n  # pinyin
omarchy-input-method cycle back                 # back to keyboard-us

# github
gh auth status                                  # jhho89 and zuma89 both: Git operations protocol: https
gh repo view firefliesai/admin-dashboard --json nameWithOwner --jq .nameWithOwner   # firefliesai/admin-dashboard, with jhho89 active

# kube
kubectl config get-contexts
kubectl config current-context                  # fireflies-ai-staging
kubens | head -3

# cloudflare
cloudflare-manager status
systemctl is-enabled warp-svc                   # disabled
systemctl is-enabled wg-quick@wgcf-personal     # disabled (no WARP at startup)
curl -s https://www.cloudflare.com/cdn-cgi/trace | grep -E '^warp='   # warp=on on Personal

# hyprland
hyprctl configerrors                            # empty
hyprctl getoption input:natural_scroll          # true
hyprctl binds -j | grep -i 'Close tab or window'
hyprctl binds -j | grep -i -E 'YouTube|WhatsApp'   # no output

# shell and bar
omarchy plugin list
omarchy toggle nightlight --status
systemctl is-active battery-charge-limit.service  # active
cat /sys/class/power_supply/BAT0/charge_control_end_threshold   # 80
omarchy-battery-limit status --shell              # supported 1, end 80
python3 -c "import json,os;d=json.load(open(os.path.expanduser('~/.config/omarchy/shell.json')));print({k:[x['id'] for x in v] for k,v in d['bar']['layout'].items()})"
```

Expected removals (each should find nothing):

```bash
ls ~/.local/share/applications | grep -i -E 'youtube|whatsapp|windows'
pacman -Q google-cloud-cli-lite
pacman -Q chromium
ls ~/.local/share/applications | grep -i -E '^X\.desktop'
```

---

## Reference

### A. Removed items (do not reinstall)

| Item | How it was removed |
|---|---|
| `google-cloud-cli-lite` (pacman) and the tarball SDK `~/google-cloud-sdk` | `sudo pacman -Rns google-cloud-cli-lite`. The `.bashrc` lines for the tarball SDK were deleted and `~/.config/gcloud` was removed. Use pacman `google-cloud-cli` (phase 1.2) instead. |
| Windows VM icon (`windows-vm.desktop`) | `rm ~/.local/share/applications/windows-vm.desktop`. The launcher came back once, so check it after updates. Its `omarchy-windows-vm` command is owned by the `omarchy` package and was left alone. The empty `~/.windows` and `~/Windows` directories were removed. |
| `chromium` (pacman) | `sudo pacman -Rns chromium`. The default browser is Google Chrome (`google-chrome`), so nothing else depends on it. `~/.config/chromium` is left on disk. |
| YouTube, WhatsApp, X web apps | `omarchy webapp remove YouTube`, `... WhatsApp`, `... X`. To add one again: `omarchy webapp install <name> <url> <icon>`. |
| Stonks plugin (`grvc.stonks`) | `omarchy plugin remove grvc.stonks --yes` |
| Electron build caches | delete `~/.cache/yay/electron37` and `~/.cache/yay/mongodb-compass` |

Left on disk on purpose: `~/.config/MongoDB Compass` (may hold saved connections), and `/var/cache/pacman/pkg` (1.4 GB; clear with `sudo paccache -rk1`).

### B. Gotchas

- **Never build Electron apps from source.** `mongodb-compass` (AUR, source) depends on `electron37`. That makes yay clone all of Chromium (about 12 GB) and compile for hours. Use `mongodb-compass-bin`. If a source build has started: `pkill -x yay; pkill -f chromium-mirror`, then delete `~/.cache/yay/electron37` and `~/.cache/yay/mongodb-compass`.
- **WARP Terms of Service gate.** Without phase 3 step 3, `cloudflare-manager` shows `unknown` for Fireflies.
- **`/usr/local/libexec` is missing on a fresh install.** Phase 3 creates it.
- **Kubernetes context drift.** `get-credentials` switches the current context. Reset to staging after each fetch (phase 6.1).
- **`gke-gcloud-auth-plugin` must be installed** (`/usr/bin`, phase 1.2), or `kubens` fails with `gke-gcloud-auth-plugin not found` and shows no namespaces.
- **Production needs `--dns-endpoint`.** An `i/o timeout` against `136.113.252.61` means the IP endpoint is blocked from this network, not a broken install. Re-fetch production with `--dns-endpoint` (phase 6.1 warnings).
- **Night light icon** showed "warm" at 6000 K. The plugin threshold is now below 6000 K.
- **Night light icon "on" but screen not warm after restarting hyprsunset.** Fixed in `local.nightlight` (re-applies the last temperature on restart or crash). To test: `hyprctl hyprsunset temperature 4000`, then `pkill -x hyprsunset; setsid uwsm-app -- hyprsunset &`, and the reported temperature returns to 4000 within about 5 s.
- **`pinyin` setup is runtime-only.** See the caveat in phase 1.5.
- **`gh repo clone` over SSH** uses the default key, which may log in as the wrong account and fail with `Repository not found`. Phase 0.2 sets HTTPS.

### C. Files in this repo for a new machine

- `omarchy-cloudflare-manager-files/`: controller, GUI, privileged helper, bar plugins, `shell.json` ordering snippet, Hyprland bind snippet.
- `omarchy-fresh-install-files/hypr-personal-snippets.lua`: the Hyprland additions from phase 4, as text.
- `omarchy-fresh-install-files/plugins/local.nightlight/`: the night light bar plugin.
- `omarchy-fresh-install-files/battery/`: patched `omarchy-battery-limit` and `battery-charge-limit.service` (phase 5.4).

Not in the repo, regenerate on each machine: `~/wgcf/*` (keys), `~/.kube/config`, and the 1Password and WARP logins.

### D. Open items

- The `cloudflare-manager` controller still calls `warp-cli` without `--accept-tos`. A fresh install needs the phase 3 step 3 workaround until the controller is changed.
- The Windows VM launcher reappeared once after deletion. Find what recreates it.
- Docker volumes were not checked (the hook blocks `docker volume ls`). The Windows VM was never started, so none are expected.

### E. History (reference machine, 29 November 2026)

- **Installed:** `vault` 2.1.1, `opentofu` 1.13.1, `terragrunt` 1.1.6, `cqlsh` 6.2.2 (uv), `google-cloud-cli` and `gke-gcloud-auth-plugin` (pacman, extra), `1password`, `1password-cli`, `wechat-bin`, `kubectl`, `kubectx`, `mongodb-compass-bin` 1.53.2, `steam` (via Omarchy), `moomoo` (AUR), `elasticvue-bin` 2.0.0 (AUR), `mongosh-bin` 2.14.3 (AUR), `postgresql-libs` 18.6 (psql client), `valkey` 9.1.2 (redis-cli), `rust` 1.99.1 (rustc, cargo), `caligula` 0.5.0 (disk image writer), `wgcf`, `wireguard-tools`, `cloudflare-warp-bin`, `superwhisper-bin` (Omarchy repo), plugins `costafot.markets` and `local.nightlight`.
- **Removed:** see section A.
- **Configured:** YouTube and WhatsApp web-app binds unbound, Chinese Simplified Pinyin input, natural scrolling, `SUPER + W` browser tab close, 1Password tiling, `alias k`, `alias ll`, kubectl completion, Kubernetes contexts for four clusters, Cloudflare WARP (Personal + Fireflies), night light tuner, Markets on the left bar.
- **Tested:** `terragrunt run --non-interactive -- apply -auto-approve` and `terragrunt run -- output` against a scratch module, both through `tofu`.
- **Rewritten:** reorganized into phases with all interactive steps grouped in phase 6, the `.bashrc` additions merged into one block, and the `wgcf-profile.conf` edit scripted with `sed`.
