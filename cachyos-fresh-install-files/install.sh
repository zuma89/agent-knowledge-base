#!/usr/bin/env bash
# Phases 0 to 5: system update, packages, shell, Cloudflare WARP (Personal),
# KDE settings, night light. Non-interactive and safe to re-run.
# Needs passwordless sudo (bootstrap.sh). Does not need any login.
#
# Env: AUR_REVIEW=1  prompt with the PKGBUILD for each AUR package (breaks unattended runs)
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_user
require_sudo

CF="$KB/omarchy-cloudflare-manager-files"

# ---------- Phase 0 ----------
phase0() {
  sudo cachyos-rate-mirrors || warn "mirror ranking failed; continuing with current mirrors"
  sudo pacman -Syu --noconfirm || return 1
  if command -v chwd >/dev/null 2>&1; then
    sudo chwd -a || warn "chwd found no profile to install"
  fi
  pkg base-devel git openssh jq ripgrep fd fzf uv
}

# ---------- Phase 1 ----------
phase1_repo_pkgs() {
  pkg kubectl kubectx opentofu terragrunt vault wgcf wireguard-tools \
      postgresql-libs valkey rust caligula steam fuse2
}

phase1_aur_pkgs() {
  command -v paru >/dev/null 2>&1 || { warn "paru not found"; return 1; }
  pkg 1password 1password-cli wechat-bin mongodb-compass-bin \
      cloudflare-warp-bin moomoo elasticvue-bin mongosh-bin
}

phase1_brew_gcloud() {
  if ! command -v brew >/dev/null 2>&1; then
    NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" || return 1
  fi
  eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"
  brew list --cask gcloud-cli >/dev/null 2>&1 || brew install --cask gcloud-cli || return 1
  if ! command -v gke-gcloud-auth-plugin >/dev/null 2>&1; then
    CLOUDSDK_CORE_DISABLE_PROMPTS=1 gcloud components install gke-gcloud-auth-plugin --quiet || return 1
  fi
}

phase1_cqlsh() {
  command -v cqlsh >/dev/null 2>&1 || uv tool install cqlsh
}

phase1_fireflies() {
  local src
  src=$(ls "$HOME"/Downloads/Fireflies-*-x64.prod.AppImage "$KB"/Fireflies-*-x64.prod.AppImage 2>/dev/null | head -1)
  if [ -f "$HOME/Applications/Fireflies.AppImage" ]; then
    return 0
  fi
  if [ -z "$src" ]; then
    needs "Fireflies AppImage not in ~/Downloads or the repo root: download it, then re-run install.sh"
    return 0
  fi
  local work
  work=$(mktemp -d)
  mkdir -p "$HOME/Applications" "$HOME/.local/share/icons/hicolor/512x512/apps" \
           "$HOME/.local/share/applications" "$HOME/.local/bin"
  mv "$src" "$HOME/Applications/Fireflies.AppImage"
  chmod +x "$HOME/Applications/Fireflies.AppImage"
  (cd "$work" && "$HOME/Applications/Fireflies.AppImage" --appimage-extract >/dev/null 2>&1) || return 1
  cp "$work/squashfs-root/fireflies.png" "$HOME/.local/share/icons/hicolor/512x512/apps/fireflies.png"
  cp "$work/squashfs-root/resources/talk-helpers/linux-talk-keys" "$HOME/.local/bin/fireflies-talk-keys"
  chmod 755 "$HOME/.local/bin/fireflies-talk-keys"
  rm -rf "$work"
  cat > "$HOME/.local/share/applications/fireflies.desktop" <<EOF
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
  update-desktop-database "$HOME/.local/share/applications"
}

phase1_pinyin() {
  pkg fcitx5-im fcitx5-chinese-addons || return 1
  grep -q '^XMODIFIERS=@im=fcitx' /etc/environment || sudo tee -a /etc/environment >/dev/null <<'EOF'
XMODIFIERS=@im=fcitx
QT_IM_MODULE=fcitx
GTK_IM_MODULE=fcitx
EOF
  if command -v kwriteconfig6 >/dev/null 2>&1; then
    kwriteconfig6 --file kwinrc --group Wayland --key InputMethod /usr/share/applications/org.fcitx.Fcitx5.desktop
  else
    needs "kwriteconfig6 missing: set Virtual Keyboard to Fcitx 5 in System Settings"
  fi
  mkdir -p "$HOME/.config/fcitx5"
  if [ -f "$HOME/.config/fcitx5/profile" ]; then
    warn "existing fcitx5 profile kept; add the Pinyin engine in fcitx5-configtool if missing"
  else
    cat > "$HOME/.config/fcitx5/profile" <<'EOF'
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
  fi
}

# ---------- Phase 2 ----------
phase2_shell() {
  local marker='# --- fresh-install additions ---'
  if ! grep -qF "$marker" "$HOME/.bashrc" 2>/dev/null; then
    cat >> "$HOME/.bashrc" <<'EOF'

# --- fresh-install additions ---
export PATH="$HOME/.local/bin:$PATH"
eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"
export PATH="/home/linuxbrew/.linuxbrew/share/google-cloud-sdk/bin:$PATH"
alias k='kubectl'
alias ll='ls -la'
source <(kubectl completion bash)
complete -o default -F __start_kubectl k
EOF
  fi
  if command -v fish >/dev/null 2>&1; then
    mkdir -p "$HOME/.config/fish"
    if ! grep -qF "$marker" "$HOME/.config/fish/config.fish" 2>/dev/null; then
      cat >> "$HOME/.config/fish/config.fish" <<'EOF'

# --- fresh-install additions ---
fish_add_path ~/.local/bin
eval (/home/linuxbrew/.linuxbrew/bin/brew shellenv fish)
fish_add_path /home/linuxbrew/.linuxbrew/share/google-cloud-sdk/bin
alias k kubectl
alias ll 'ls -la'
kubectl completion fish | source
EOF
    fi
  fi
}

# ---------- Phase 3 ----------
phase3_cloudflare() {
  [ -d "$CF" ] || { warn "missing $CF"; return 1; }

  sudo systemctl enable --now systemd-resolved || return 1
  resolvectl status >/dev/null 2>&1 || { warn "resolvectl not working"; return 1; }

  sudo mkdir -p /usr/local/libexec
  sudo install -o root -g root -m 755 "$CF/cloudflare-manager-privileged" /usr/local/libexec/cloudflare-manager-privileged
  install -D -m 755 "$CF/cloudflare-manager" "$HOME/.local/bin/cloudflare-manager"
  install -D -m 755 "$CF/cloudflare-manager-gui" "$HOME/.local/bin/cloudflare-manager-gui"

  # WARP Terms of Service gate (needs warp-svc running)
  if command -v warp-cli >/dev/null 2>&1; then
    sudo systemctl start warp-svc && sleep 2
    printf 'y\n' | script -qc 'warp-cli registration show' /dev/null >/dev/null 2>&1 || true
  else
    warn "warp-cli missing (cloudflare-warp-bin failed to install?)"
    return 1
  fi

  # Personal profile
  mkdir -p "$HOME/wgcf"
  (
    cd "$HOME/wgcf" || exit 1
    if [ ! -f wgcf-account.toml ]; then
      wgcf register --accept-tos || exit 1
      chmod 600 wgcf-account.toml
    fi
    [ -f wgcf-profile.conf ] || wgcf generate || exit 1
    if ! grep -q '^PostUp = resolvectl' wgcf-profile.conf; then
      sed -i -e '/^DNS = /d' \
        -e '/^\[Interface\]/a PostUp = resolvectl dns %i 1.1.1.1 1.0.0.1\nPostUp = resolvectl domain %i ~.\nPreDown = resolvectl revert %i' \
        wgcf-profile.conf
    fi
    sudo install -o root -g root -m 600 wgcf-profile.conf /etc/wireguard/wgcf-personal.conf
  ) || return 1

  if sudo wg-quick up wgcf-personal; then
    curl -fsS --max-time 15 https://www.cloudflare.com/cdn-cgi/trace | grep -E '^(warp|loc)=' || warn "trace check failed"
    sudo wg-quick down wgcf-personal
  else
    sudo wg-quick down wgcf-personal 2>/dev/null
    return 1
  fi

  sudo systemctl enable wg-quick@wgcf-personal.service || return 1
  # Resting state: warp-svc off. login.sh starts it for the Fireflies registration.
  sudo systemctl disable --now warp-svc 2>/dev/null || true
}

# ---------- Phase 4 ----------
phase4_desktop() {
  mkdir -p "$HOME/.local/share/applications"
  cat > "$HOME/.local/share/applications/cloudflare-manager-gui.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Cloudflare manager
Exec=$HOME/.local/bin/cloudflare-manager-gui
Icon=network-vpn
Terminal=false
Categories=Network;
X-KDE-Shortcuts=Meta+Alt+C
EOF
  update-desktop-database "$HOME/.local/share/applications"

  if [ -f "$HOME/Applications/Fireflies.AppImage" ]; then
    mkdir -p "$HOME/.config/autostart"
    cat > "$HOME/.config/autostart/fireflies.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Fireflies
Exec=$HOME/Applications/Fireflies.AppImage
X-KDE-autostart-after=panel
EOF
  fi

  # Natural scrolling over KWin D-Bus. Needs a running Plasma session.
  if command -v qdbus6 >/dev/null 2>&1 && qdbus6 org.kde.KWin >/dev/null 2>&1; then
    local d ok=0
    for d in $(qdbus6 org.kde.KWin /org/kde/KWin/InputDevice org.kde.KWin.InputDeviceManager.devicesSysNames 2>/dev/null); do
      if [ "$(qdbus6 org.kde.KWin "/org/kde/KWin/InputDevice/$d" org.kde.KWin.InputDevice.supportsNaturalScroll 2>/dev/null)" = true ]; then
        qdbus6 org.kde.KWin "/org/kde/KWin/InputDevice/$d" org.kde.KWin.InputDevice.naturalScroll true && ok=1
      fi
    done
    [ "$ok" -eq 1 ] || needs "natural scrolling: System Settings, Mouse & Touchpad"
  else
    needs "natural scrolling: no KWin session reachable; set it in System Settings, Mouse & Touchpad"
  fi

  needs "Fireflies push-to-talk (hold key) and SUPER+W close-tab have no KDE equivalent"
}

# ---------- Phase 5 ----------
phase5_nightlight() {
  command -v kwriteconfig6 >/dev/null 2>&1 || { needs "night light: set 4000 K night in System Settings, Night Light"; return 0; }
  kwriteconfig6 --file kwinrc --group NightColor --key Active true
  kwriteconfig6 --file kwinrc --group NightColor --key Mode Automatic
  kwriteconfig6 --file kwinrc --group NightColor --key NightTemperature 4000
  qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null || true
}

step "phase 0: mirrors, update, GPU driver, base tools" phase0
step "phase 1.1: repo packages"                          phase1_repo_pkgs
step "phase 1.1: AUR packages"                           phase1_aur_pkgs
step "phase 1.2: Homebrew + gcloud"                      phase1_brew_gcloud
step "phase 1.3: cqlsh"                                  phase1_cqlsh
step "phase 1.4: Fireflies AppImage"                     phase1_fireflies
step "phase 1.5: Chinese input"                          phase1_pinyin
step "phase 2: shell setup"                              phase2_shell
step "phase 3: Cloudflare WARP (Personal)"               phase3_cloudflare
step "phase 4: desktop"                                  phase4_desktop
step "phase 5: night light"                              phase5_nightlight

needs "log out and in (or reboot) for /etc/environment, fcitx5, the KDE shortcut and Night Light"
needs "run ./login.sh for gcloud, Kubernetes, WARP Fireflies and 1Password logins"
summary
