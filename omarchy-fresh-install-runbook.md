# Omarchy Fresh-Install Runbook

**Written:** 29 November 2026
**Machine:** Lenovo laptop (i5-8300H, 15 GB RAM, Intel UHD 630 + GTX 1050 Ti), Omarchy 4.5.0-3 (Arch), Hyprland 0.56 (Lua config), Quickshell bar, SATA SSD with LUKS + btrfs root.
**Purpose:** Record everything installed, removed and fixed on this machine since the fresh install, so a new Omarchy machine can be brought to the same state with the steps below, in order.

Companion files in this repo:
- `omarchy-cloudflare-manager.md`: full Cloudflare/WARP rebuild guide (sections 4 and 6.8 and 6.9 are the fresh-install details). This runbook summarises it and points there.
- `omarchy-fresh-install-files/`: copies of the personal config and plugin files (see section 9).

**Secrets:** nothing in this repo holds keys or tokens. The WireGuard profile (`~/wgcf/wgcf-profile.conf`), the wgcf account file (`~/wgcf/wgcf-account.toml`), the 1Password and WARP login sessions, and `~/.kube/config` are never committed. Regenerate or log in on each machine.

**Rule for installs:** on Omarchy, install with `pacman` (official repos) first, then `yay` (AUR), then `brew`. Use a vendor tarball only when none of those has it. This keeps updates on `omarchy update` / `yay -Syu` / `brew upgrade`.

---

## 0. Order of operations

1. Base Omarchy, first boot, updates (`omarchy update`).
2. Package installs (section 1).
3. Linux Homebrew and gcloud (section 2).
4. Kubernetes contexts (section 3).
5. Cloudflare WARP (section 4). Needs a browser login and a root step.
6. Hyprland and shell configuration (sections 5 to 7).
7. Apps and launchers (section 8).
8. Verification (section 10).

Steps marked **(you)** need your browser login, a password prompt, or your decision. Everything else can be run unattended. Passwordless sudo was available during the install session.

---

## 1. Packages

### 1.1 pacman (official repos)

```bash
sudo pacman -S --needed 1password 1password-cli      # Omarchy repo
sudo pacman -S --needed wechat-bin                    # Omarchy repo, Tencent official client
sudo pacman -S --needed kubectl kubectx               # extra
sudo pacman -S --needed opentofu terragrunt           # extra; terragrunt uses tofu by default
sudo pacman -S --needed vault                         # extra; HashiCorp Vault CLI, see 1.6c
sudo pacman -S --needed mongodb-compass-bin           # see 1.3, do not use the source build
sudo pacman -S --needed wgcf wireguard-tools          # Cloudflare WARP, see section 4
sudo pacman -S --needed steam                         # better via section 1.4
```

### 1.2 yay (AUR)

```bash
yay -S --needed cloudflare-warp-bin                   # official WARP client, AUR
yay -S --needed moomoo                                # moomoo desktop, official .deb with pinned sha256
```

### 1.3 Do not build from source

`mongodb-compass` (AUR, source) depends on `electron37`. That makes yay clone all of Chromium (about 12 GB) and compile for hours. Use `mongodb-compass-bin` instead. If a source build has started: `pkill -x yay; pkill -f chromium-mirror`, then delete `~/.cache/yay/electron37` and `~/.cache/yay/mongodb-compass`.

### 1.4 Steam

```bash
omarchy install gaming steam
```

Omarchy installs the 32-bit GPU drivers that match the machine first, then `steam`. Steam starts at the end; sign in on first run.

### 1.5 Fireflies (desktop app, not a package)

No Linux package exists. Download the AppImage (`Fireflies-2.0.8-x64.prod.AppImage` was used) into `~/Downloads`, then:

```bash
mkdir -p ~/Applications
mv ~/Downloads/Fireflies-*-x64.prod.AppImage ~/Applications/Fireflies.AppImage
chmod +x ~/Applications/Fireflies.AppImage
```

Launcher entry and icon (from the AppImage itself):

```bash
cd /tmp && ~/Applications/Fireflies.AppImage --appimage-extract >/dev/null 2>&1
mkdir -p ~/.local/share/icons/hicolor/512x512/apps ~/.local/share/applications
cp /tmp/squashfs-root/fireflies.png ~/.local/share/icons/hicolor/512x512/apps/fireflies.png
cp /tmp/squashfs-root/resources/talk-helpers/linux-talk-keys ~/.local/bin/fireflies-talk-keys   # dictation helper, see 5.3
chmod 755 ~/.local/bin/fireflies-talk-keys
rm -rf /tmp/squashfs-root
cat > ~/.local/share/applications/fireflies.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Fireflies
GenericName=Meeting notetaker
Exec=/home/hilaryho/Applications/Fireflies.AppImage %U
Icon=fireflies
Terminal=false
Categories=Office;
MimeType=x-scheme-handler/fireflies;
StartupWMClass=Fireflies
EOF
update-desktop-database ~/.local/share/applications
```

Fireflies has no `--version` that exits cleanly; do not run it from a shell and leave it running.

### 1.6 Linux Homebrew and gcloud

```bash
NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
echo 'eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"' >> ~/.bashrc
eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"
brew doctor
```

Homebrew suggests `sudo pacman -S base-devel` for source builds. Not needed so far.

Full gcloud CLI on Linux is the Homebrew cask (the AUR has only `google-cloud-cli-lite`, which lacks components):

```bash
brew install --cask gcloud-cli
```

Plugin used for GKE:

```bash
gcloud components install gke-gcloud-auth-plugin --quiet
echo 'export PATH="/home/linuxbrew/.linuxbrew/share/google-cloud-sdk/bin:$PATH"' >> ~/.bashrc
```

The `gke-gcloud-auth-plugin` binary sits in the SDK `bin` directory, which must be on `PATH`. Verify with `command -v gke-gcloud-auth-plugin`.

**Removed and not to reinstall:** `google-cloud-cli-lite` (pacman), and the hand-installed tarball SDK at `~/google-cloud-sdk`. Their `.bashrc` lines were deleted, and `~/.config/gcloud` was removed.

### 1.6a CQL shell (ScyllaDB / Cassandra)

`cqlsh` is the CQL client for both ScyllaDB and Apache Cassandra. Install with uv, not a database server:

```bash
uv tool install cqlsh          # installs ~/.local/share/uv/tools/cqlsh, links ~/.local/bin/cqlsh
cqlsh --version                # expect cqlsh 6.2.2 (or later)
```

`~/.local/bin` is on `PATH` through `~/.bashrc` (Omarchy `env` line), so new shells find `cqlsh`. Connect to a cluster with `cqlsh <host> <port>`; no server was installed on this machine. Update with `uv tool upgrade cqlsh`.

### 1.6b OpenTofu and Terragrunt

OpenTofu replaces Terraform. Terragrunt uses `tofu` on `PATH` by default (`--tf-path` default, `$TG_TF_PATH` override), so no `terraform` binary is needed.

```bash
sudo pacman -S --needed opentofu terragrunt
tofu version                   # expect OpenTofu v1.13.1 or later
terragrunt --version           # expect terragrunt 1.1.6 or later
```

Tested with a scratch module: `terragrunt run --non-interactive -- apply -auto-approve` and `terragrunt run -- output` both ran through `tofu`.

### 1.6c HashiCorp Vault (CLI)

Official repos (`extra`). Install with pacman, not the HashiCorp tarball or Homebrew tap. The package also creates a `vault` system user and group (UID/GID 960) and a `vault` daemon unit. The unit is not enabled, and no server was configured on this machine.

```bash
sudo pacman -S --needed vault
vault version                  # expect Vault v2.1.1 or later
```

Point the CLI at a server with `VAULT_ADDR` (for example in `~/.bashrc`) before any command.

### 1.7 Removed packages and apps (do not reinstall)

| Item | How it was removed |
|---|---|
| `google-cloud-cli-lite` | `sudo pacman -Rns google-cloud-cli-lite` |
| `superwhisper-bin` | `sudo pacman -Rns superwhisper-bin`, plus `omarchy plugin remove superwhisper-panel --yes`, plus removing `superwhisper.panel` from `shell.json` `tray` |
| Windows VM icon (`windows-vm.desktop`) | `rm ~/.local/share/applications/windows-vm.desktop`. The launcher came back once, so check it after updates. Its `omarchy-windows-vm` command is owned by the `omarchy` package and was left alone. The empty `~/.windows` and `~/Windows` directories were removed. |
| YouTube, WhatsApp, X web apps | `omarchy webapp remove YouTube`, `... WhatsApp`, `... X` |
| Stonks plugin (`grvc.stonks`) | `omarchy plugin remove grvc.stonks --yes` |
| Electron build caches | `~/.cache/yay/electron37`, `~/.cache/yay/mongodb-compass` |

Left on disk on purpose: `~/.config/superwhisper` and `~/.local/share/superwhisper` (settings, history). `~/.config/MongoDB Compass` (may hold saved connections). `/var/cache/pacman/pkg` (1.4 GB; clear with `sudo paccache -rk1`).

### 1.8 Chinese input (Simplified Pinyin, fcitx5)

Omarchy runs fcitx5 by default (`INPUT_METHOD=fcitx`, `XMODIFIERS=@im=fcitx`, `QT_IM_MODULE=fcitx`). The `pinyin` preset (`/usr/share/omarchy/default/input-methods/presets.json`) uses `fcitx5-chinese-addons` from the official repos. No Hyprland edit is needed.

```bash
omarchy setup input pinyin     # installs fcitx5-chinese-addons if missing, then adds the pinyin engine to the live fcitx5 group
```

Switch input with **SUPER + I** (Omarchy default, `omarchy-input-method cycle`). **SUPER + SHIFT + I** cycles back. A lone Shift toggles Pinyin and Latin input (`Shift_L` in `~/.config/fcitx5/config`). Ctrl+Space stays with tmux/Herdr.

Verify:

```bash
busctl --user call org.fcitx.Fcitx5 /controller org.fcitx.Fcitx.Controller1 InputMethodGroupInfo s Default   # expect "keyboard-us" and "pinyin"
omarchy-input-method cycle && fcitx5-remote -n   # expect pinyin
omarchy-input-method cycle back                   # back to keyboard-us
```

Caveat: `omarchy setup input pinyin` writes the live fcitx5 profile (`~/.config/fcitx5/profile`). It does not update `/etc/omarchy/input-method`, which still says `INPUT_METHOD=none`. If the profile resets, rerun `omarchy setup input pinyin` after login.

---

## 2. Kubernetes

Install (section 1.1): `kubectl`, `kubectx`. Plugin: `gke-gcloud-auth-plugin` (section 1.6).

Login first **(you)**:

```bash
gcloud auth login            # browser login as hilary@fireflies.ai
gcloud config set project fireflies-ai    # optional default
```

Clusters found on this account:

| Project ID | Display name | Cluster | Location | Context name set |
|---|---|---|---|---|
| `staging-fireflies` | fireflies-ai-staging | `staging` | us-central1 | `fireflies-ai-staging` (default) |
| `fireflies-ai` | fireflies-ai | `production` | us-central1 | `fireflies-ai-production` |
| `fireflies-ai` | fireflies-ai | `cicd` | us-central1 | (see below) |
| `fireflies-ai-ci-cd` | fireflies-ai-ci-cd | `cicd` | us-central1 | `fireflies-ai-cicd` |
| `k8s-monitor-lifecycle` | fireflies-ai-monitoring | `monitoring` | us-central1 | `fireflies-ai-monitoring-lifecycle` |

Note: project `fireflies-ai` also lists `cicd` and `monitoring` clusters, and `fireflies-ai-ci-cd` lists `cicd`. Check which you need with `gcloud container clusters list --project <id>`.

Fetch credentials and rename the context (run for each cluster):

```bash
gcloud container clusters get-credentials staging --region us-central1 --project staging-fireflies
kubectl config rename-context gke_staging-fireflies_us-central1_staging fireflies-ai-staging

gcloud container clusters get-credentials production --region us-central1 --project fireflies-ai
kubectl config rename-context gke_fireflies-ai_us-central1_production fireflies-ai-production

gcloud container clusters get-credentials monitoring --region us-central1 --project k8s-monitor-lifecycle
kubectl config rename-context gke_k8s-monitor-lifecycle_us-central1_monitoring fireflies-ai-monitoring-lifecycle

gcloud container clusters get-credentials cicd --region us-central1 --project fireflies-ai-ci-cd
kubectl config rename-context gke_fireflies-ai-ci-cd_us-central1_cicd fireflies-ai-cicd

kubectl config use-context fireflies-ai-staging      # always reset: get-credentials switches the current context
```

Warnings:
- `get-credentials` changes the current context. The last run made production current, and the next `kubens` call timed out against it. Check `kubectl config current-context` before any command.
- `fireflies-ai-staging` is a 98-node cluster.
- `kubens` needs the auth plugin on `PATH` in new shells (section 1.6).

Shell setup (added to `~/.bashrc`):

```bash
alias k='kubectl'
source <(kubectl completion bash)
complete -o default -F __start_kubectl k
```

---

## 3. Shell (`~/.bashrc`)

Final additions to `~/.bashrc`, in this order after the Omarchy `source` lines:

```bash
eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"
export PATH="/home/linuxbrew/.linuxbrew/share/google-cloud-sdk/bin:$PATH"
alias k='kubectl'
alias ll='ls -la'                      # all files incl. hidden, long format
source <(kubectl completion bash)
complete -o default -F __start_kubectl k
```

Known noise: `source ~/.bashrc` prints `bash: hash: hashing disabled`. Cause: Omarchy's `default/bash/shell` runs `set +h`, and the `mise activate` hook calls `hash -r`. It exits 0 and is harmless. To silence it, define `hash() { :; }` in `~/.bashrc` after the Omarchy source lines. Do not edit `/usr/share/omarchy`.

---

## 4. Cloudflare WARP (Personal + Fireflies, mutually exclusive)

Full detail: `omarchy-cloudflare-manager.md`. Summary of the working sequence:

1. **Packages** (sections 1.1, 1.2): `wgcf`, `wireguard-tools`, `cloudflare-warp-bin`.
2. **Privileged helper** (root step):
   ```bash
   sudo mkdir -p /usr/local/libexec
   sudo install -o root -g root -m 755 ~/Documents/Github/agent-knowledge-base/omarchy-cloudflare-manager-files/cloudflare-manager-privileged /usr/local/libexec/cloudflare-manager-privileged
   ```
   `cloudflare-manager-privileged check` prints `Expected a non-root Polkit caller.` when run directly. That is correct.
3. **User controller and GUI:**
   ```bash
   R=~/Documents/Github/agent-knowledge-base/omarchy-cloudflare-manager-files
   install -D -m 755 $R/cloudflare-manager ~/.local/bin/cloudflare-manager
   install -D -m 755 $R/cloudflare-manager-gui ~/.local/bin/cloudflare-manager-gui
   ```
4. **Terms of Service gate (required, otherwise Fireflies shows `unknown`):**
   ```bash
   printf 'y\n' | script -qc 'warp-cli registration show' /dev/null
   ```
   Then `warp-cli status` works without `--accept-tos`.
5. **Fireflies enrolment (you, browser login):**
   ```bash
   sudo systemctl start warp-svc
   warp-cli --accept-tos registration new firefliesai
   warp-cli --accept-tos registration show     # Account type: Team
   warp-cli connect && warp-cli status         # expect Status update: Connected
   warp-cli disconnect
   sudo systemctl is-enabled warp-svc          # expect disabled (leave it so)
   ```
6. **Personal profile (creates a new Cloudflare WARP account):**
   ```bash
   mkdir -p ~/wgcf && cd ~/wgcf
   wgcf register --accept-tos
   chmod 600 wgcf-account.toml
   wgcf generate
   ```
   Edit `~/wgcf/wgcf-profile.conf`: delete the `DNS = ...` line in `[Interface]`. Add these lines to `[Interface]`:
   ```
   PostUp = resolvectl dns %i 1.1.1.1 1.0.0.1
   PostUp = resolvectl domain %i ~.
   PreDown = resolvectl revert %i
   ```
   Install and test (root step):
   ```bash
   sudo install -o root -g root -m 600 ~/wgcf/wgcf-profile.conf /etc/wireguard/wgcf-personal.conf
   sudo wg-quick up wgcf-personal
   curl -s https://www.cloudflare.com/cdn-cgi/trace | grep -E '^(warp|loc)='   # expect warp=on
   sudo wg-quick down wgcf-personal
   ```
7. **Boot and resting state:**
   ```bash
   sudo systemctl enable wg-quick@wgcf-personal.service
   cloudflare-manager connect personal
   cloudflare-manager status          # Active connection : PERSONAL
   ```
   Intended resting state: Personal on at boot, Fireflies off, `warp-svc` disabled at boot.
8. **Bind:** `SUPER + ALT + C` opens the GTK window (in `bindings.lua`, see section 5.1). Bar plugin: `local.cloudflare-manager` on the right, before `omarchy.power`, with `local.power-menu` last (see section 6).

Shared Omarchy-side files: `omarchy-cloudflare-manager-files/plugins/local.cloudflare-manager/` and `local.power-menu/`. Copy with `cp -r` into `~/.config/omarchy/plugins/`, then `omarchy plugin validate` each.

---

## 5. Hyprland (`~/.config/hypr/`)

Always: back up before editing (`cp file file.bak.$(date +%s)`), then `hyprctl reload && hyprctl configerrors`.

Personal additions are collected in `omarchy-fresh-install-files/hypr-personal-snippets.lua`. Apply them to the matching files:

### 5.1 Bindings (`bindings.lua`)
- `o.bind("SUPER + ALT + C", "Cloudflare manager", "/home/hilaryho/.local/bin/cloudflare-manager-gui")`
- `SUPER + W` closes the browser **tab** in Chromium-based, Firefox-based and `brave-origin` windows (sends `CTRL + W`), and closes the window elsewhere. Implemented as `o.rebind("SUPER + W", "Close tab or window", close_browser_tab_or_window)`. Omarchy's default was "Close window". `SUPER + Q` still closes windows.
  - Brave Origin has no browser tag from Omarchy, so the function matches its window class `brave-origin` directly.
- Fireflies push-to-talk: `o.bind_hold("ALT + Alt_R", ...)` and `o.bind_hold("ALT + SPACE", ...)` call `~/.local/bin/fireflies-talk-keys --talk-start` / `--talk-stop`. The helper is a copy of `resources/talk-helpers/linux-talk-keys` from the AppImage. The Fireflies app must be running. Omarchy's own ALT+SPACE and Right Alt dictation bindings only load when a dictation backend is installed. They conflict with these if one is reinstalled.

- Omarchy's default YouTube and WhatsApp web app binds are removed because the apps are removed:
  ```lua
  hl.unbind("SUPER + SHIFT + Y")
  hl.unbind("SUPER + SHIFT + ALT + G")
  ```
  `hl.unbind` removes every bind on that chord, so only use it when no personal bind shares the chord.
- Superwhisper's `CTRL + ALT + Space` (toggle) and `Escape` (cancel) binds were runtime-only, not in any config. `hyprctl reload` does not clear them. Remove with `hyprctl eval 'hl.unbind("CTRL + ALT + space")'` and `hyprctl eval 'hl.unbind("Escape")'`. They do not return after a Hyprland restart.
- Verify: `hyprctl binds -j` should show no entries whose description contains `Superwhisper`, `YouTube` or `WhatsApp`.

### 5.2 Input (`input.lua`): natural scrolling for mouse and touchpad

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

Check: `hyprctl getoption input:natural_scroll` and `input:touchpad:natural_scroll` both `true`.

### 5.3 Windows (`hyprland.lua`)
- 1Password tiles instead of floating (Omarchy floats it by default):
  ```lua
  o.window("^(1[pP]assword|com\\.onepassword\\.OnePassword)$", { tag = "-floating-window", tile = true })
  ```
- Fireflies starts minimized (hidden special workspace; open it with `SUPER + S`):
  ```lua
  o.window({ class = "^Fireflies$" }, { workspace = "special silent" })
  ```

### 5.4 Autostart (`autostart.lua`)
```lua
o.launch_on_start("/home/hilaryho/Applications/Fireflies.AppImage")
```

### 5.5 Browser
Omarchy's `browser.lua` tags Chromium-based and Firefox-based browsers. The `SUPER + W` rule above uses those tags.

---

## 6. Omarchy shell and bar

Edit with `omarchy bar move <id> --section <left|right|center>` where possible. It keeps `shell.json` valid. Back up with `cp ~/.config/omarchy/shell.json ~/.config/omarchy/shell.json.bak-<name>`.

Target layout on this machine:

| Section | Order |
|---|---|
| left | `omarchy.menu`, `omarchy.workspaces`, `costafot.markets` |
| right | `omarchy.tray`, `local.nightlight`, `omarchy.keyboard-layout`, `omarchy.agents`, `omarchy.bluetooth`, `omarchy.network`, `omarchy.audio`, `omarchy.monitor`, `local.cloudflare-manager`, `omarchy.power`, `local.power-menu` |
| center | `omarchy.clock` (plus defaults) |
| tray | empty |

Note: the Cloudflare and power-menu ordering rule (cloud before `omarchy.power`, power menu last) is in `omarchy-cloudflare-manager.md` section 4.6.

### 6.1 Plugins to install

| Plugin | Source | Install |
|---|---|---|
| `local.cloudflare-manager`, `local.power-menu` | this repo (`omarchy-cloudflare-manager-files/plugins/`) | `cp -r` into `~/.config/omarchy/plugins/` |
| `local.nightlight` | this repo (`omarchy-fresh-install-files/plugins/local.nightlight/`) | `cp -r` into `~/.config/omarchy/plugins/`, then `omarchy plugin enable local.nightlight right` |
| `costafot.markets` | https://github.com/CostaFot/omarchy-markets | `omarchy plugin add https://github.com/CostaFot/omarchy-markets.git --enable --yes`, then `omarchy bar move costafot.markets --section left` |

Review third-party plugin code before `--yes`. `omarchy plugin add` runs in the unsandboxed shell. The Markets plugin was reviewed: it calls only CoinGecko, Frankfurter and Yahoo Finance over `urllib`, with no subprocesses.

Removed: `grvc.stonks` (Stonks) and `superwhisper-panel`.

### 6.2 Night light

Built in: `hyprsunset`. `omarchy toggle nightlight` switches between 4000 K and 6500 K, with 6000 K as "off". The `local.nightlight` bar plugin tunes the live temperature with `hyprctl hyprsunset temperature <K>` (Warmer/Cooler ±250 K, Night 4000 K, Day 6500 K). Changes reset when hyprsunset restarts. The permanent schedule lives in `~/.config/hypr/hyprsunset.conf`.

---

## 7. Other configuration

- **Cloudflare:** section 4.
- **kubectl:** section 2.
- **1Password CLI:** `op` is at `/usr/bin/op`. Sign in with `op signin` **(you)**.
- **moomoo:** `/opt/moomoo/Launch`, launcher `moomoo.desktop`. Log in **(you)**.
- **WeChat:** `wechat.desktop`. Log in **(you)**.

---

## 8. Apps and launchers

| App | Install | Launch notes |
|---|---|---|
| 1Password | pacman (section 1.1) | tiled by the rule in 5.3 |
| 1Password CLI | pacman | `op` |
| Steam | `omarchy install gaming steam` | `omarchy/steam.lua` floats the Steam windows |
| WeChat | pacman `wechat-bin` | Tencent official |
| moomoo | yay `moomoo` | Desktop client, not OpenD |
| Fireflies | AppImage (section 1.5) | minimized at login, dictation via 5.1 |
| Cloudflare manager | section 4 | `SUPER + ALT + C` |
| Kubernetes tools | pacman `kubectl`, `kubectx` | section 2 |

Removed web app launchers: YouTube, WhatsApp, X (`omarchy webapp remove`). To add them again: `omarchy webapp install <name> <url> <icon>`.

---

## 9. Files in this repo for a new machine

- `omarchy-cloudflare-manager-files/`: controller, GUI, privileged helper, bar plugins, `shell.json` ordering snippet, Hyprland bind snippet.
- `omarchy-fresh-install-files/hypr-personal-snippets.lua`: the Hyprland additions from section 5, as text.
- `omarchy-fresh-install-files/plugins/local.nightlight/`: the night light bar plugin.

Not in the repo, regenerate on each machine: `~/wgcf/*` (keys), the Fireflies AppImage and its extracted helper, `~/.kube/config`, 1Password and WARP logins.

---

## 10. Verification checklist

```bash
# packages
pacman -Q 1password 1password-cli wechat-bin kubectl kubectx mongodb-compass-bin steam wgcf wireguard-tools cloudflare-warp-bin moomoo 2>&1
brew list --cask gcloud-cli
command -v gcloud gke-gcloud-auth-plugin kubectl kubens op cqlsh tofu terragrunt vault
cqlsh --version
tofu version | head -1
terragrunt --version | head -1
vault version

# input
busctl --user call org.fcitx.Fcitx5 /controller org.fcitx.Fcitx.Controller1 InputMethodGroupInfo s Default   # includes "pinyin"

# kube
kubectl config get-contexts
kubectl config current-context                  # expect fireflies-ai-staging
kubens | head -3

# cloudflare
cloudflare-manager status
systemctl is-enabled warp-svc                   # disabled
systemctl is-enabled wg-quick@wgcf-personal     # enabled
curl -s https://www.cloudflare.com/cdn-cgi/trace | grep -E '^warp='   # warp=on on Personal

# hyprland
hyprctl configerrors                            # empty
hyprctl getoption input:natural_scroll          # true
hyprctl binds -j | grep -i 'Close tab or window'

# shell
omarchy plugin list
omarchy toggle nightlight --status
python3 -c "import json,os;d=json.load(open(os.path.expanduser('~/.config/omarchy/shell.json')));print({k:[x['id'] for x in v] for k,v in d['bar']['layout'].items()})"
```

Expected removals: `command -v superwhisper` (none), `ls ~/.local/share/applications | grep -i -E 'youtube|whatsapp|windows'` (none), `pacman -Q google-cloud-cli-lite` (not installed).

---

## 11. Change log (this machine, 29 November 2026)

- **Installed:** `vault` 2.1.1 (pacman, HashiCorp Vault CLI), `opentofu` 1.13.1 and `terragrunt` 1.1.6 (pacman; replaces Terraform), `cqlsh` 6.2.2 via uv (ScyllaDB/Cassandra CLI), Linux Homebrew 7.0.17, gcloud-cli cask, `gke-gcloud-auth-plugin`, `1password`, `1password-cli`, `wechat-bin`, `kubectl`, `kubectx`, `mongodb-compass-bin` (1.53.2), `steam` (via Omarchy), `moomoo` (AUR), `wgcf`, `wireguard-tools`, `cloudflare-warp-bin`, Fireflies AppImage, `costafot.markets` plugin, `local.nightlight` plugin.
- **Removed:** `google-cloud-cli-lite`, the gcloud tarball SDK, `superwhisper-bin` and its plugin/tray entry, `grvc.stonks`, YouTube/WhatsApp/X web apps, the Windows VM launcher icon, and their caches.
- **Configured:** YouTube and WhatsApp web-app binds unbound (`hl.unbind`), Superwhisper runtime binds removed, Chinese Simplified Pinyin input (fcitx5, `omarchy setup input pinyin`, SUPER + I to switch; section 1.8), natural scrolling, `SUPER + W` browser tab close, Fireflies push-to-talk keys, 1Password tiling, Fireflies minimized autostart, `alias k`, `alias ll`, kubectl completion, Kubernetes contexts for four clusters, Cloudflare WARP (Personal + Fireflies), night light tuner, Markets on the left bar.
- **Fixed:**
  - Electron source build pulling all of Chromium: killed, use the `-bin` packages.
  - `kubens` failing on `gke-gcloud-auth-plugin not found`: plugin now on `PATH`.
  - `kubens` timing out: current context had moved to production. Reset to staging.
  - `cloudflare-manager` showing `unknown`: WARP Terms of Service not accepted.
  - `/usr/local/libexec` missing on the fresh install.
  - Cloudflare guide updated and pushed in `dad2f5c`.
  - Night light icon showing "warm" at 6000 K: threshold set to below 6000 K.
  - `source ~/.bashrc` hash warning: documented, harmless.

---

## 12. Open items

- The `cloudflare-manager` controller still calls `warp-cli` without `--accept-tos`. A fresh install needs the section 4 step 4 workaround until the controller is changed.
- The Windows VM launcher reappeared once after deletion. Find what recreates it.
- Docker volumes were not checked (the hook blocks `docker volume ls`). The Windows VM was never started, so none are expected.
- Fireflies dictation is untested end to end. The app must be running for the keys to work.
- `~/.bashrc` still contains the `kubectl` completion block at the end; keep it after the `brew shellenv` line.
