# CachyOS Fresh-Install Runbook

**Written:** 1 December 2026
**Based on:** `omarchy-fresh-install-runbook.md` (29 November 2026). Same phases, same tools, same logins. Omarchy-specific parts are replaced with CachyOS equivalents.
**Target machine:** fresh CachyOS (Arch-based) from `cachyos-desktop-linux-261123.iso`, KDE Plasma on Wayland, btrfs root, optional LUKS.
**Purpose:** Bring a new CachyOS machine to the same working state as the Omarchy reference machine, in one pass, in the order below.
**Status:** Not yet run end to end on a CachyOS machine. Steps marked **(unverified)** are assumptions to check on first run.

## Quick start (scripts)

The phases below are implemented as scripts in `cachyos-fresh-install-files/`. You do not need Claude Code to run them. Claude Code is optional and can drive the same scripts.

```bash
sudo pacman -S --needed git openssh            # then restore ~/.ssh (incl. the github-zuma alias)
mkdir -p ~/Documents/Github && cd ~/Documents/Github
git clone git@github-zuma:zuma89/agent-knowledge-base.git
cd agent-knowledge-base/cachyos-fresh-install-files
./run-all.sh                                   # asks for your sudo password once
```

`run-all.sh` runs the scripts below in order and always removes the passwordless sudo grant on exit. Options: `--no-claude` (skip the Claude Code install), `--skip-login` (skip phase 6).

| Script | Phase | Notes |
|---|---|---|
| `bootstrap.sh` | B | Temporary passwordless sudo, base tools, Claude Code. Password prompt once. |
| `install.sh` | 0 to 5 | Non-interactive, idempotent, no logins. Keeps going after a failed step and prints a summary of failures and "needs you" items. `AUR_REVIEW=1` shows each PKGBUILD (prompts). |
| `login.sh` | 6 | Interactive. gcloud, Kubernetes contexts, WARP Fireflies, 1Password CLI. Skips logins already done. |
| `verify.sh` | 7 | Read-only checks, non-zero exit on failure. |
| `teardown.sh` | 8 | Removes `/etc/sudoers.d/90-claude-bootstrap`. |
| `lib.sh` | | Shared helpers. Sourced, not run. |

`install.sh` installs AUR packages with `paru --skipreview` so it can run unattended. That runs each PKGBUILD without you reading it. Set `AUR_REVIEW=1` to review them instead.

The scripts are syntax-checked but have never run on a CachyOS machine. Treat the first run as a test and read the summary.

The rest of this document describes what each script does, for reading and for running a single step by hand.

## How to use this runbook

This runbook is executed by Claude Code, not by hand. You do a short bootstrap (phase B), then Claude runs phases 0 to 5, 7 and 8 without prompting you.

- **Phase B (you, about 5 minutes):** grant passwordless sudo, install Claude Code, log in to it, restore your SSH key, start Claude with the handoff prompt.
- **Phases 0 to 5 (Claude):** run unattended. Every command uses `sudo -n`-safe, non-interactive flags.
- **Phase 6 (you, then Claude):** browser logins cannot be automated. Claude lists them, you log in, Claude finishes the steps that depend on them. This is the only human step after phase B.
- **Phases 7 and 8 (Claude):** verify, then remove the passwordless sudo grant.
- Reference sections after phase 8 hold the do-not-install list, gotchas, file index and history.

**Claude's rules while executing:**

- Run phases in order. Stop and report on the first command that fails; do not skip ahead.
- Never print, log or commit secrets (WARP keys, tokens, `~/.kube/config`, 1Password data).
- Use non-interactive flags (`--noconfirm`, `--needed`, `NONINTERACTIVE=1`). Never run a command that waits for input.
- A step tagged **(unverified)** may be wrong. Check the result, and if it fails, report it instead of improvising.
- Steps Claude cannot do (GUI-only settings, downloads that need a login) go in a final "needs you" list. Do not fake them.

**Prerequisite:** CachyOS is installed and you are logged in to the desktop, with network up and your backup (`~/.ssh`, dotfiles) within reach. Put the Fireflies AppImage in `~/Downloads` (or the repo root, where `.gitignore` keeps it out of git) first if you want phase 1.4 to run: there is no stable download URL, so Claude skips that step when the file is missing. Installer choices used: btrfs, LUKS on if the machine can be lost, systemd-boot or limine on UEFI, KDE Plasma. Secure Boot off. The installer step is destructive (it erases the target disk), so back up first.

**Install rule:** on CachyOS, install with `pacman` (official and CachyOS repos) first, then `paru` (AUR; ships with CachyOS, `yay` also works), then `brew`. Use a vendor tarball only when none of those has it. This keeps updates on `sudo pacman -Syu` / `paru -Syu` / `brew upgrade`. If `pacman -S` reports `target not found`, use `paru -S` for that package.

**Secrets:** nothing in this repo holds keys or tokens. The WireGuard profile (`~/wgcf/wgcf-profile.conf`), the wgcf account file (`~/wgcf/wgcf-account.toml`), the 1Password and WARP login sessions, and `~/.kube/config` are never committed. Regenerate or log in on each machine.

**Companion files in this repo:**

- `omarchy-cloudflare-manager.md`: full Cloudflare/WARP rebuild guide. Phase 3 summarises it.
- `omarchy-cloudflare-manager-files/`: controller, GUI and privileged helper are reused here. Its bar plugins, `shell.json` snippet and Hyprland bind snippet are Omarchy-only and are not used.
- `omarchy-fresh-install-files/`: not used on CachyOS (`hypr-personal-snippets.lua` and the night light plugin are Omarchy-only).

## Contents

| Phase | What | Who |
|---|---|---|
| B | Bootstrap: passwordless sudo, install Claude Code, handoff | **you** |
| 0 | Prepare: update the system, clone this repo | Claude |
| 1 | Install packages and tools | Claude |
| 2 | Shell setup (`~/.bashrc`) | Claude |
| 3 | Cloudflare WARP: everything except the Fireflies login | Claude |
| 4 | Desktop configuration (KDE Plasma) | Claude |
| 5 | Night light | Claude |
| 6 | Logins and sign-ins: gcloud and Kubernetes, WARP for Fireflies, apps | **you**, then Claude |
| 7 | Verification | Claude |
| 8 | Teardown: remove passwordless sudo | Claude |
| Reference | Do-not-install list, gotchas, files, open items, history | read |

---

## Phase B. Bootstrap **(you)**

### B.1 Passwordless sudo

Claude needs root for package installs, services and `/etc` edits, and cannot type a password. Grant it a temporary sudoers drop-in. Run this once in a terminal, entering your password when asked:

```bash
echo "$USER ALL=(ALL) NOPASSWD: ALL" | sudo tee /etc/sudoers.d/90-claude-bootstrap >/dev/null
sudo chmod 440 /etc/sudoers.d/90-claude-bootstrap
sudo visudo -cf /etc/sudoers.d/90-claude-bootstrap     # must print: parsed OK
sudo -n true && echo "passwordless sudo works"
```

Security note: while this file exists, any process running as your user can become root without a password. That includes Claude and anything it installs or runs. Phase 8 removes it. If the run stops early, remove it yourself: `sudo rm /etc/sudoers.d/90-claude-bootstrap`. Do not leave it in place on a machine that holds anything you care about. If you would rather scope it, replace `ALL` with a comma-separated list of absolute command paths (`/usr/bin/pacman`, `/usr/bin/systemctl`, `/usr/bin/tee`, `/usr/bin/install`, `/usr/bin/mkdir`, `/usr/bin/wg-quick`, `/usr/bin/chwd`, `/usr/bin/cachyos-rate-mirrors`, `/usr/bin/ln`, `/usr/bin/sed`). This is more work to maintain and a missing entry stops the run.

### B.2 Install Claude Code

```bash
sudo pacman -S --needed --noconfirm git curl openssh
curl -fsSL https://claude.ai/install.sh | bash          # native installer, puts claude in ~/.local/bin
export PATH="$HOME/.local/bin:$PATH"
claude --version
```

Read the installer script before piping it to bash if you want to: `curl -fsSL https://claude.ai/install.sh | less`. An AUR package for Claude Code exists as an alternative, but the native installer is the supported route.

### B.3 Log in to Claude Code **(you)**

```bash
claude            # follow the browser login, then exit with /exit
```

This is a browser login and cannot be automated.

### B.4 Restore the SSH key

Phase 0 clones this repo over SSH (`git@github-zuma:...`). Restore `~/.ssh` from your backup, including the `github-zuma` host alias in `~/.ssh/config`:

```bash
chmod 700 ~/.ssh && chmod 600 ~/.ssh/id_* ~/.ssh/config
ssh -T git@github-zuma                                  # expect a "successfully authenticated" greeting
```

### B.5 Fetch the runbook and hand off

The runbook lives in this repo, so clone it first (phase 0 later only pulls updates):

```bash
mkdir -p ~/Documents/Github && cd ~/Documents/Github
git clone git@github-zuma:zuma89/agent-knowledge-base.git
cd agent-knowledge-base
```

Start Claude with the handoff prompt. `--allowedTools` pre-approves the tools it needs so it does not stop to ask:

```bash
claude --allowedTools "Bash,Read,Write,Edit" \
  "Execute cachyos-fresh-install-runbook.md in this directory. Follow its 'Claude's rules while executing'. Run phases 0 to 5 in order with no questions. At phase 6, print the login checklist and wait for me. After I confirm, finish phase 6, then run phases 7 and 8. At the end, report what passed, what failed, and what needs me."
```

Use `--permission-mode acceptEdits` instead if you want file edits auto-approved but shell commands still prompting (this defeats the no-intervention goal). Do not use `--dangerously-skip-permissions` on a machine you have not backed up: with passwordless sudo it gives the session unrestricted root.

---

## Phase 0. Prepare

```bash
sudo cachyos-rate-mirrors          # rank mirrors (CachyOS helper)
sudo pacman -Syu --noconfirm       # never run -Sy alone: partial upgrades break Arch
```

Reboot if the kernel or glibc updated.

GPU drivers. List the matching profile and install it:

```bash
chwd --list
sudo chwd -a                       # NVIDIA machines: confirm afterwards with nvidia-smi
```

Install the base tools the rest of the runbook assumes:

```bash
sudo pacman -S --needed --noconfirm base-devel git openssh jq ripgrep fd fzf uv
```

The repo was already cloned in phase B.5. Confirm it and set `KB`:

```bash
export KB=~/Documents/Github/agent-knowledge-base
test -d "$KB/omarchy-cloudflare-manager-files" && git -C "$KB" pull --ff-only
```

Phase 3 uses `$KB`. Each Claude `Bash` call starts a fresh shell, so set `KB` again in every command that uses it.

---

## Phase 1. Install packages and tools

### 1.1 pacman and paru

```bash
sudo pacman -S --needed --noconfirm kubectl kubectx                 # extra
sudo pacman -S --needed --noconfirm opentofu terragrunt             # extra; terragrunt uses tofu by default
sudo pacman -S --needed --noconfirm vault                           # HashiCorp Vault CLI. If not found, use paru (vault-bin)
sudo pacman -S --needed --noconfirm wgcf wireguard-tools            # Cloudflare WARP (phase 3)
sudo pacman -S --needed --noconfirm postgresql-libs                 # psql client only, no server
sudo pacman -S --needed --noconfirm valkey                          # provides redis-cli and valkey-cli; no server started
sudo pacman -S --needed --noconfirm rust                            # rustc, cargo, rustfmt, clippy
sudo pacman -S --needed --noconfirm caligula                        # TUI for writing disk images
sudo pacman -S --needed --noconfirm steam                           # needs multilib (enabled on CachyOS) and lib32 GPU drivers from chwd

paru -S --needed --noconfirm 1password 1password-cli                # AUR
paru -S --needed --noconfirm wechat-bin                             # AUR, Tencent official client
paru -S --needed --noconfirm mongodb-compass-bin                    # use -bin, never the source build (see Gotchas)
paru -S --needed --noconfirm cloudflare-warp-bin                    # official WARP client, AUR
paru -S --needed --noconfirm moomoo                                 # moomoo desktop, official .deb with pinned sha256
paru -S --needed --noconfirm elasticvue-bin                         # Elasticvue, GUI for Elasticsearch
paru -S --needed --noconfirm mongosh-bin                            # MongoDB Shell (CLI), prebuilt binary
```

Read each AUR PKGBUILD that `paru` shows before you accept it. AUR packages run arbitrary build scripts.

`mongosh` is not in the official repos. Use `mongosh-bin`: it is the prebuilt binary, so there is no source build. Check with `mongosh --version`. Connect with `mongosh "<connection string>"`. No MongoDB server runs on this machine; `mongodb-compass-bin` is the GUI client.

`psql` comes from `postgresql-libs`, which ships the client only. Do not install `postgresql` unless a local server is needed. `redis-cli` comes from `valkey`, since Arch dropped the `redis` package. `valkey` ships `redis-cli` and `valkey-cli` and does not enable its service.

`caligula` writes disk images (ISO to USB) and runs as root. It is a raw block writer: pick the target USB stick in the TUI and never the system disk. Run it only when you need it.

`rust` from the official repos includes `rustc` and `cargo`, so `rustup` is not needed. Do not install a second toolchain through `rustup` alongside it, because the two conflict on `PATH`.

Elasticvue installs `/usr/bin/elasticvue` and `elasticvue.desktop`, so it appears in the app launcher. It has no dependencies and needs no login. Add each Elasticsearch cluster inside the app.

Steam starts at the end of install; sign in on first run (phase 6). For the full CachyOS gaming bundle, `sudo pacman -S cachyos-gaming-meta` is optional and not part of the reference setup.

Vault notes: the package creates a `vault` system user and group and a `vault` daemon unit. The unit is not enabled and no server was configured. Point the CLI at a server with `VAULT_ADDR` (for example in `~/.bashrc`) before any command.

Terragrunt uses `tofu` on `PATH` by default (`--tf-path` default, `$TG_TF_PATH` override), so no `terraform` binary is needed.

### 1.2 Linux Homebrew and gcloud

The full gcloud CLI on Linux is the Homebrew cask. The AUR has only `google-cloud-cli-lite`, which lacks components.

```bash
NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"
brew doctor
brew install --cask gcloud-cli

# gke-gcloud-auth-plugin lives in the SDK bin directory, which must be on PATH
export PATH="/home/linuxbrew/.linuxbrew/share/google-cloud-sdk/bin:$PATH"
gcloud components install gke-gcloud-auth-plugin --quiet
command -v gke-gcloud-auth-plugin
```

The permanent `~/.bashrc` lines for these come in phase 2. The `export`/`eval` above only cover the current shell. `base-devel` (phase 0) is already installed for Homebrew source builds.

### 1.3 CQL shell (ScyllaDB / Cassandra)

`cqlsh` is the CQL client for both ScyllaDB and Apache Cassandra. Install it with uv, not a database server.

```bash
mkdir -p ~/.local/bin && export PATH="$HOME/.local/bin:$PATH"
uv tool install cqlsh          # installs ~/.local/share/uv/tools/cqlsh, links ~/.local/bin/cqlsh
cqlsh --version                # expect cqlsh 6.2.2 or later
```

`~/.local/bin` is put on `PATH` permanently in phase 2. Connect with `cqlsh <host> <port>`. No server runs on this machine. Update with `uv tool upgrade cqlsh`.

### 1.4 Fireflies desktop app (AppImage, not a package)

No Linux package exists. The AppImage (`Fireflies-2.0.8-x64.prod.AppImage` was used) must already be in `~/Downloads` or the repo root (phase B prerequisite). **If `ls ~/Downloads/Fireflies-*-x64.prod.AppImage` finds nothing, Claude skips 1.4, phase 4.4 and the Fireflies sign-in, and lists them under "needs you".** Otherwise run:

```bash
mkdir -p ~/Applications
mv ~/Downloads/Fireflies-*-x64.prod.AppImage ~/Applications/Fireflies.AppImage
chmod +x ~/Applications/Fireflies.AppImage

# launcher entry, icon and dictation helper, extracted from the AppImage itself
cd /tmp && ~/Applications/Fireflies.AppImage --appimage-extract >/dev/null 2>&1
mkdir -p ~/.local/share/icons/hicolor/512x512/apps ~/.local/share/applications ~/.local/bin
cp /tmp/squashfs-root/fireflies.png ~/.local/share/icons/hicolor/512x512/apps/fireflies.png
cp /tmp/squashfs-root/resources/talk-helpers/linux-talk-keys ~/.local/bin/fireflies-talk-keys
chmod 755 ~/.local/bin/fireflies-talk-keys
rm -rf /tmp/squashfs-root
cat > ~/.local/share/applications/fireflies.desktop <<EOF
[Desktop Entry]
Type=Application
Name=Fireflies
GenericName=Meeting notetaker
Exec=$HOME/Applications/Fireflies.AppImage %U
Icon=fireflies
Terminal=false
Categories=Office;
MimeType=x-scheme-handler/fireflies;
StartupWMClass=Fireflies
EOF
update-desktop-database ~/.local/share/applications
cd ~
```

AppImages need FUSE 2: `sudo pacman -S --needed --noconfirm fuse2` if the AppImage will not start. Fireflies has no `--version` that exits cleanly. Do not run it from a shell and leave it running.

### 1.5 Chinese input (Simplified Pinyin, fcitx5)

CachyOS does not preconfigure fcitx5 the way Omarchy does. Install and wire it up:

```bash
sudo pacman -S --needed --noconfirm fcitx5-im fcitx5-chinese-addons
```

Add the input-method variables to `/etc/environment` (needed by X11 and GTK apps; read at next login). The `grep` guard keeps a re-run from duplicating lines:

```bash
grep -q '^XMODIFIERS=@im=fcitx' /etc/environment || sudo tee -a /etc/environment >/dev/null <<'EOF'
XMODIFIERS=@im=fcitx
QT_IM_MODULE=fcitx
GTK_IM_MODULE=fcitx
EOF
```

On KDE Plasma Wayland, set the virtual keyboard to Fcitx 5 and add the Pinyin engine to the profile, without the GUI **(unverified)**:

```bash
kwriteconfig6 --file kwinrc --group Wayland --key InputMethod /usr/share/applications/org.fcitx.Fcitx5.desktop
mkdir -p ~/.config/fcitx5
test -f ~/.config/fcitx5/profile || cat > ~/.config/fcitx5/profile <<'EOF'
[Groups/0]
Name=Default
Default Layout=us
DefaultIM=pinyin

[Groups/0/Items/0]
Name=keyboard-us
Layout=

[Groups/0/Items/1]
Name=pinyin
Layout=

[GroupOrder]
0=Default
EOF
```

Both take effect after the next login. If the `.desktop` file name differs, check `ls /usr/share/applications | grep -i fcitx`. If an existing `profile` is present, Claude leaves it and reports it, since overwriting would drop other engines. The variables take effect at next login, so the final check in phase 7 reads the files, not the live environment.

Switching: Ctrl+Space is the fcitx5 default. It conflicts with tmux/Herdr. To match the Omarchy setup (a lone Shift toggles Pinyin and Latin), set the trigger key in `~/.config/fcitx5/config` under `[Hotkey/TriggerKeys]` to `0=Shift_L` **(unverified)**.

---

## Phase 2. Shell setup (`~/.bashrc`)

**CachyOS defaults to fish, not bash.** Check with `echo $SHELL`. This runbook targets bash. Either switch with `chsh -s /bin/bash` (log out and in), or use the fish block below.

Append this block once to `~/.bashrc`, after any existing lines. Order matters: `brew shellenv` first, then the gcloud `PATH`, then the kubectl completion.

```bash
cat >> ~/.bashrc <<'EOF'

# --- fresh-install additions ---
export PATH="$HOME/.local/bin:$PATH"
eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"
export PATH="/home/linuxbrew/.linuxbrew/share/google-cloud-sdk/bin:$PATH"
alias k='kubectl'
alias ll='ls -la'                      # all files incl. hidden, long format
source <(kubectl completion bash)
complete -o default -F __start_kubectl k
EOF
```

Fish equivalent, if you keep fish (append to `~/.config/fish/config.fish`):

```fish
fish_add_path ~/.local/bin
eval (/home/linuxbrew/.linuxbrew/bin/brew shellenv fish)
fish_add_path /home/linuxbrew/.linuxbrew/share/google-cloud-sdk/bin
alias k kubectl
alias ll 'ls -la'
kubectl completion fish | source
```

`kubens` needs the gcloud auth plugin on `PATH` in new shells, which the `PATH` line provides. `~/.local/bin` must be on `PATH` for `cqlsh`, `cloudflare-manager` and `fireflies-talk-keys`.

---

## Phase 3. Cloudflare WARP (Personal + Fireflies, mutually exclusive)

Full detail: `omarchy-cloudflare-manager.md` (its section 4 and sections 6.8 and 6.9 are the fresh-install details). This phase does everything that does not need your browser. The Fireflies login is in phase 6.

Packages (`wgcf`, `wireguard-tools`, `cloudflare-warp-bin`) were installed in phase 1.

The Personal profile uses `resolvectl` for DNS, so `systemd-resolved` must be running. CachyOS uses NetworkManager and may not enable it. **(unverified)**

```bash
sudo systemctl enable --now systemd-resolved
resolvectl status | head -5                      # must print link and DNS info, not an error
```

If NetworkManager and `systemd-resolved` fight over `/etc/resolv.conf`, link it: `sudo ln -sf /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf`.

```bash
export KB=~/Documents/Github/agent-knowledge-base
R=$KB/omarchy-cloudflare-manager-files

# 1. Privileged helper (root step). /usr/local/libexec may be missing on a fresh install.
sudo mkdir -p /usr/local/libexec
sudo install -o root -g root -m 755 $R/cloudflare-manager-privileged /usr/local/libexec/cloudflare-manager-privileged

# 2. User controller and GUI
install -D -m 755 $R/cloudflare-manager ~/.local/bin/cloudflare-manager
install -D -m 755 $R/cloudflare-manager-gui ~/.local/bin/cloudflare-manager-gui

# 3. WARP Terms of Service gate. Required, otherwise the Fireflies state shows "unknown".
printf 'y\n' | script -qc 'warp-cli registration show' /dev/null
warp-cli status                          # now works without --accept-tos
```

The controller and GUI were written for Omarchy. The GUI needs GTK and a polkit agent; KDE provides a polkit agent. Check the dependency list in `omarchy-cloudflare-manager.md` and install what it names. **(unverified)**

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

# Start Personal at boot (does not start it now)
sudo systemctl enable wg-quick@wgcf-personal.service
cd ~
```

The `sed` edit deletes the `DNS = ...` line in `[Interface]` and adds the two `PostUp` lines and the `PreDown` line.

**Intended resting state:** Personal on at boot, Fireflies off, `warp-svc` disabled at boot. Phase 6 finishes it.

The Omarchy bar plugins (`local.cloudflare-manager`, `local.power-menu`) do not exist here. Launch the GUI from a KDE shortcut instead (phase 4.1).

---

## Phase 4. Desktop configuration (KDE Plasma)

The Omarchy runbook configured Hyprland here. On KDE Plasma the same personal settings are set by file with `kwriteconfig6`, so Claude can apply them without the GUI. Every step in this phase is **(unverified)**: KDE config keys change between Plasma releases. Claude applies each, checks it with `kreadconfig6`, and lists any that did not stick under "needs you". If you installed a Hyprland desktop on CachyOS instead, adapt `omarchy-fresh-install-files/hypr-personal-snippets.lua`. It uses the Omarchy `o.` Lua helpers, which plain Hyprland lacks, so it needs rewriting.

### 4.1 Shortcuts

The Cloudflare manager launcher with a global shortcut. KDE reads `X-KDE-Shortcuts` from a `.desktop` file:

```bash
cat > ~/.local/share/applications/cloudflare-manager-gui.desktop <<EOF
[Desktop Entry]
Type=Application
Name=Cloudflare manager
Exec=$HOME/.local/bin/cloudflare-manager-gui
Icon=network-vpn
Terminal=false
Categories=Network;
X-KDE-Shortcuts=Meta+Alt+C
EOF
update-desktop-database ~/.local/share/applications
```

The shortcut registers at next login. Not reproduced, listed as "needs you":

- Fireflies push-to-talk. The Omarchy setup used hold-to-talk binds (`ALT + Alt_R` and `ALT + SPACE`) calling `~/.local/bin/fireflies-talk-keys --talk-start` and `--talk-stop`. KDE shortcuts fire on press only and cannot run a command on release.
- `SUPER + W` close-tab-in-browser. Omarchy did it with a Hyprland function.

### 4.2 Natural scrolling

Per-device libinput settings in `kcminputrc` are keyed by vendor and product ID, so a single generic key does not work. Claude lists the devices with `qdbus6 org.kde.KWin /org/kde/KWin/InputDevice org.kde.KWin.InputDeviceManager.devicesSysNames` and sets `naturalScroll` on each pointer device over D-Bus, for example `qdbus6 org.kde.KWin /org/kde/KWin/InputDevice/event5 org.kde.KWin.InputDevice.naturalScroll true`. Check with the matching property read. If the tools are missing or the call fails, list it under "needs you": System Settings, Mouse & Touchpad, enable **Natural scrolling**.

### 4.3 Windows

No rule needed for 1Password. It tiles or floats as normal windows do on Plasma. The "Fireflies starts minimized in a hidden workspace" rule is Omarchy-specific. Closest equivalent: autostart (4.4), then close the window to the tray.

### 4.4 Autostart

Skip if 1.4 was skipped.

```bash
test -f ~/Applications/Fireflies.AppImage && {
  mkdir -p ~/.config/autostart
  cat > ~/.config/autostart/fireflies.desktop <<EOF
[Desktop Entry]
Type=Application
Name=Fireflies
Exec=$HOME/Applications/Fireflies.AppImage
X-KDE-autostart-after=panel
EOF
}
```

### 4.5 Check

```bash
ls ~/.local/share/applications/cloudflare-manager-gui.desktop
ls ~/.config/autostart/fireflies.desktop
```

---

## Phase 5. Night light

The Omarchy bar plugin and `hyprsunset` do not apply. KDE has Night Light built in. Set it by file to match the reference machine (4000 K night, 6500 K day) **(unverified)**:

```bash
kwriteconfig6 --file kwinrc --group NightColor --key Active true
kwriteconfig6 --file kwinrc --group NightColor --key Mode Automatic
kwriteconfig6 --file kwinrc --group NightColor --key NightTemperature 4000
kreadconfig6 --file kwinrc --group NightColor --key NightTemperature   # expect 4000
qdbus6 org.kde.KWin /KWin reconfigure
```

The Markets bar plugin (`costafot.markets`) has no equivalent here.

---

## Phase 6. Logins and sign-ins **(you, then Claude)**

Claude cannot complete a browser login. Handoff:

1. Claude prints this checklist and stops: `gcloud auth login`, `warp-cli registration new firefliesai` (needs `sudo systemctl start warp-svc` first, which Claude does), `op signin`, plus app sign-ins for 1Password, Steam, WeChat, moomoo and Fireflies.
2. You run the login commands yourself. In Claude Code, type them with the `!` prefix so they run in the session, for example `! gcloud auth login --no-launch-browser`. Sign in to the GUI apps from the launcher.
3. You tell Claude "logins done". Claude runs every command below that depends on a login (cluster credentials, WARP connect, resting state) and verifies each.

Nothing in this phase can be pre-authorised. If a login is skipped, Claude skips the steps that depend on it and lists them under "needs you".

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

gcloud container clusters get-credentials production --region us-central1 --project fireflies-ai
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

### 6.2 Cloudflare WARP for Fireflies

```bash
sudo systemctl start warp-svc
warp-cli --accept-tos registration new firefliesai        # browser login
warp-cli --accept-tos registration show                   # Account type: Team
warp-cli connect && warp-cli status                       # expect Status update: Connected
warp-cli disconnect
sudo systemctl is-enabled warp-svc                        # expect disabled (leave it so)
```

Then set the resting state (Personal on):

```bash
cloudflare-manager connect personal
cloudflare-manager status                                 # Active connection : PERSONAL
```

### 6.3 App sign-ins

| App | Action |
|---|---|
| 1Password CLI | `op signin` |
| 1Password | sign in in the app |
| Steam | sign in on first start |
| WeChat | log in (`wechat.desktop`) |
| moomoo | log in (`/opt/moomoo/Launch`, `moomoo.desktop`). Desktop client, not OpenD. |
| Fireflies | start it from the launcher and sign in. It autostarts afterwards. |

---

## Phase 7. Verification

```bash
# system
systemctl --failed                              # empty
sudo btrfs filesystem usage / | head -5         # sanity check on btrfs installs

# packages
pacman -Q 1password 1password-cli wechat-bin kubectl kubectx mongodb-compass-bin steam wgcf wireguard-tools cloudflare-warp-bin moomoo elasticvue-bin mongosh-bin 2>&1
brew list --cask gcloud-cli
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
fcitx5-remote -n                                # keyboard-us or pinyin; toggle and re-run to see it change
echo $XMODIFIERS $QT_IM_MODULE $GTK_IM_MODULE   # after re-login: @im=fcitx fcitx fcitx

# kube
kubectl config get-contexts
kubectl config current-context                  # fireflies-ai-staging
kubens | head -3

# cloudflare
cloudflare-manager status
systemctl is-enabled warp-svc                   # disabled
systemctl is-enabled wg-quick@wgcf-personal     # enabled
curl -s https://www.cloudflare.com/cdn-cgi/trace | grep -E '^warp='   # warp=on on Personal
resolvectl status | head -5                     # no error

# desktop
ls ~/.local/share/applications/cloudflare-manager-gui.desktop
ls ~/.config/autostart/fireflies.desktop        # present only if 1.4 ran
grep -c fcitx /etc/environment                  # 3
kreadconfig6 --file kwinrc --group NightColor --key NightTemperature   # 4000
```

Expected absences (each should find nothing):

```bash
pacman -Q google-cloud-cli-lite
command -v superwhisper
```

---

## Phase 8. Teardown (Claude)

Remove the passwordless sudo grant from phase B.1. Run this last, after phase 7:

```bash
sudo rm -f /etc/sudoers.d/90-claude-bootstrap
sudo -n true 2>&1 | head -1                              # expect: sudo: a password is required
```

Claude then prints the final report: phases that passed, steps that failed, and the "needs you" list (skipped Fireflies AppImage, push-to-talk, `SUPER + W`, any KDE setting that did not stick, any skipped login). A reboot (or at least logging out and in) is needed for `/etc/environment`, fcitx5, the KDE shortcut and Night Light to take effect.

---

## Reference

### A. Do not install

| Item | Why |
|---|---|
| `google-cloud-cli-lite` (pacman or AUR) and the tarball SDK `~/google-cloud-sdk` | Lacks components. Use the Homebrew cask (phase 1.2). |
| `superwhisper-bin` | Removed from the reference machine. |
| `mongodb-compass` (source build) | Pulls in `electron37` and builds Chromium. Use `-bin`. |
| A second Rust toolchain via `rustup` | Conflicts with the repo `rust` package on `PATH`. |

The Omarchy runbook also removed the Windows VM launcher, the YouTube, WhatsApp and X web apps, and the Stonks plugin. These do not exist on CachyOS.

### B. Gotchas

- **Never build Electron apps from source.** `mongodb-compass` (AUR, source) depends on `electron37`. That makes paru clone all of Chromium (about 12 GB) and compile for hours. Use `mongodb-compass-bin`. If a source build has started: `pkill -x paru`, then delete the build directory under `~/.cache/paru/clone/`.
- **Fish is the default shell on CachyOS.** The runbook blocks target bash. See phase 2.
- **`~/.local/bin` is not on `PATH` by default.** Phase 2 adds it. Without it `cqlsh` and `cloudflare-manager` are not found.
- **`systemd-resolved` may be off.** The Personal WireGuard profile calls `resolvectl`. Phase 3 enables it.
- **WARP Terms of Service gate.** Without phase 3 step 3, `cloudflare-manager` shows `unknown` for Fireflies.
- **`/usr/local/libexec` may be missing on a fresh install.** Phase 3 creates it.
- **Kubernetes context drift.** `get-credentials` switches the current context. Reset to staging after each fetch (phase 6.1).
- **`gke-gcloud-auth-plugin` must be on `PATH`** in every shell, or `kubens` fails with `gke-gcloud-auth-plugin not found`. Phase 2 handles it.
- **Passwordless sudo is a temporary root grant.** Phase 8 removes it. If a run dies early, delete `/etc/sudoers.d/90-claude-bootstrap` yourself.
- **Each Claude `Bash` call is a fresh shell.** Variables such as `KB` and `PATH` additions do not carry over. Re-export them in each call.
- **Never run `pacman -Sy` alone.** Always `pacman -Syu`. A partial upgrade can break the system.
- **AUR packages run build scripts.** Read the PKGBUILD before accepting it.

### C. Files in this repo for a new machine

- `omarchy-cloudflare-manager-files/`: `cloudflare-manager`, `cloudflare-manager-gui` and `cloudflare-manager-privileged` are used in phase 3. The rest of the folder is Omarchy-only.
- `omarchy-fresh-install-files/`: not used.

Not in the repo, regenerate on each machine: `~/wgcf/*` (keys), the Fireflies AppImage and its extracted helper, `~/.kube/config`, and the 1Password and WARP logins.

### D. Open items

- This runbook has not been run on a CachyOS machine. Every **(unverified)** step needs a first-run check, then remove the tag.
- Unattended execution is untested. Confirm `claude --allowedTools "Bash,Read,Write,Edit"` runs the whole of phases 0 to 5 without a permission prompt. If it prompts, add the missing tool or a `Bash(...)` allow rule.
- Browser logins (Claude Code, gcloud, WARP Team, 1Password, app sign-ins) cannot be automated. Possible later work: a 1Password service account token and a gcloud service account key, kept out of the repo, to cut phase 6.
- Fireflies push-to-talk (hold to talk) has no KDE equivalent for press-and-release. Check the app's own setting or add a key-hold tool.
- `SUPER + W` close-tab-in-browser is not reproduced on KDE.
- The `cloudflare-manager` controller still calls `warp-cli` without `--accept-tos`. A fresh install needs the phase 3 step 3 workaround until the controller is changed.
- The `cloudflare-manager-gui` dependencies on CachyOS are unchecked.
- Decide whether to keep the default KDE desktop or install Hyprland on CachyOS. If Hyprland, phase 4 and 5 need a rewrite.

### E. History

- **1 December 2026 (later):** reworked for Claude-executed runs. Added phase B (passwordless sudo, Claude Code install, handoff prompt), phase 8 (sudo teardown), `--noconfirm` on every package command, file-based KDE settings in phases 1.5, 4 and 5, and a split human/Claude phase 6.
- **1 December 2026:** ported from `omarchy-fresh-install-runbook.md` (written 29 November 2026). Omarchy commands (`omarchy update`, `omarchy setup input`, `omarchy plugin`, `omarchy install gaming steam`), Hyprland Lua config and bar plugins were replaced with `pacman`/`paru`, `chwd`, KDE settings and fcitx5 setup. Added `uv`, `fuse2`, `~/.local/bin` on `PATH`, `systemd-resolved` and the fish note, which Omarchy provided by default.
- **Tested:** nothing yet on CachyOS. Package versions in phase 7 come from the Omarchy reference machine.
