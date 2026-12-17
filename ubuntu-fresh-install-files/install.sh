#!/usr/bin/env bash
# Phases 0 to 5 of ubuntu-fresh-install-runbook.md: system update, apt repos (vendor
# repos plus the local "extras" repo), one apt transaction for every package, the
# self-registering .debs, Superwhisper, user toolchains and AI CLIs, Chinese input,
# fonts, zsh (Oh My Zsh, Dracula, Starship), Cloudflare WARP (Personal), GNOME, night light.
#
# Every app ends up updated by `sudo apt update && sudo apt upgrade`:
#   - vendor apt repos (and the repos Chrome, Claude desktop and ChatGPT add themselves);
#   - /var/lib/ubuntu-extras/repo, refreshed by ubuntu-extras-update from an apt
#     Pre-Invoke hook, for apps without an apt repo;
#   - a Post-Invoke-Success hook that updates the user's own toolchains on `sudo apt update`.
#
# Non-interactive and safe to re-run. Needs passwordless sudo (bootstrap.sh). No login needed.
#
# Usage: install.sh [--only phase,...] [--skip phase,...] [--list]
# Env:   AI_APPS="claude-code claude-desktop ..."  choose AI apps (default: $AI_DEFAULT below)
#        WITH_STEAM=0                               skip Steam
#        WITH_DOCKER=0                              skip Docker Engine
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

PHASES="base repos apt debs superwhisper user input fonts shell cloudflare desktop nightlight battery"
AI_ALL="claude-code claude-desktop chatgpt antigravity agy grok codex copilot opencode openmausbot superwhisper gemini cursor"
AI_DEFAULT="claude-code claude-desktop chatgpt antigravity agy grok codex copilot opencode openmausbot superwhisper cursor"
AI_APPS=${AI_APPS:-$AI_DEFAULT}
WITH_STEAM=${WITH_STEAM:-1}
WITH_DOCKER=${WITH_DOCKER:-1}

only=""
skip=""
while [ $# -gt 0 ]; do
  case "$1" in
    --only) only=",$2,"; shift 2 ;;
    --skip) skip=",$2,"; shift 2 ;;
    --list) echo "phases: $PHASES"; echo "AI apps: $AI_ALL"; echo "AI default: $AI_DEFAULT"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

want()  { { [ -z "$only" ] || [[ $only == *",$1,"* ]]; } && [[ $skip != *",$1,"* ]]; }
ai()    { [[ " $AI_APPS " == *" $1 "* ]]; }

require_user
require_sudo

CF="$KB/omarchy-cloudflare-manager-files"
EXTRAS_BIN=/usr/local/sbin/ubuntu-extras-update
EXTRAS_REPO=/var/lib/ubuntu-extras/repo

# Items the extras repo builds (ubuntu-extras-update names) and the packages they produce.
extras_items() {
  local x="mongodb-compass elasticvue moomoo wechat zoom go terragrunt wgcf caligula starship nerd-fonts"
  [ "$WITH_DOCKER" = 1 ] && x+=" k3d"
  ai antigravity && x+=" antigravity"
  ai openmausbot && x+=" openmausbot"
  ai cursor && x+=" cursor"
  echo "$x"
}
extras_packages() {
  local x="mongodb-compass elasticvue moomoo wechat zoom go-official terragrunt-bin wgcf-bin caligula-bin starship-bin fonts-nerd-local"
  [ "$WITH_DOCKER" = 1 ] && x+=" k3d-bin"
  ai antigravity && x+=" antigravity"
  ai openmausbot && x+=" openmausbot"
  ai cursor && x+=" cursor"
  echo "$x"
}

# ---------- Phase 0: base system ----------
phase_base() {
  # universe + multiverse (Steam, kubectx, fonts). deb822 on 24.04+.
  local s=/etc/apt/sources.list.d/ubuntu.sources
  if [ -f "$s" ] && ! grep -q '^Components:.*multiverse' "$s"; then
    sudo sed -i -E '/^Components:/{/universe/!s/$/ universe/;/multiverse/!s/$/ multiverse/}' "$s"
  fi
  if [ "$WITH_STEAM" = 1 ] && ! dpkg --print-foreign-architectures | qgrep -x i386; then
    sudo dpkg --add-architecture i386
  fi
  apt_get update || return 1
  apt_get full-upgrade || return 1
  apt_install ca-certificates curl wget gnupg git openssh-client jq unzip zstd xz-utils file \
              build-essential pkg-config ripgrep fd-find fzf htop btop tree python3 \
              software-properties-common apt-transport-https apt-utils desktop-file-utils || return 1
  # GPU driver (NVIDIA etc.) on real hardware only.
  if ! in_container && have ubuntu-drivers; then
    sudo ubuntu-drivers install || warn "ubuntu-drivers found nothing to install"
  fi
}

# ---------- Phase 1a: apt repos (vendor + local extras), then one apt update ----------
# suite_for <dists-url-with-@CN@> [<component> <package>]: this release's codename if
# the repo serves it (and, if given, lists <package> in <component>), else noble.
suite_for() {
  local cn base idx
  for cn in "$CODENAME" noble; do
    base=${1//@CN@/$cn}
    curl -fsI --max-time 20 "$base/Release" >/dev/null 2>&1 || continue
    if [ -n "${3:-}" ]; then
      idx=$(curl -fsSL --max-time 30 "$base/$2/binary-$ARCH/Packages.gz" 2>/dev/null | gunzip 2>/dev/null)
      [[ $idx == *$'\n'"Package: $3"$'\n'* || $idx == "Package: $3"$'\n'* ]] || continue
    fi
    echo "$cn"
    return 0
  done
  echo noble
}

# The local extras repo: tool, settings, apt hooks and the source entry.
setup_extras() {
  sudo install -m 755 "$HERE/ubuntu-extras-update" "$EXTRAS_BIN" || return 1
  printf '%s\n' \
    '# Read by ubuntu-extras-update (written by ubuntu-fresh-install install.sh).' \
    "EXTRAS=\"$(extras_items)\"" \
    '# 1: `sudo apt update` also updates the invoking user'"'"'s nvm Node, rustup, uv, AI CLIs, Oh My Zsh.' \
    'USER_UPDATES=1' \
    '# Minutes between upstream checks (the apt timer runs apt update twice a day).' \
    'MIN_INTERVAL_MIN=60' | sudo tee /etc/ubuntu-extras.conf >/dev/null
  sudo tee /etc/apt/apt.conf.d/99ubuntu-extras >/dev/null <<EOF
// ubuntu-extras: apps without an apt repo, kept current by apt update && apt upgrade.
APT::Update::Pre-Invoke { "if [ -x $EXTRAS_BIN ]; then $EXTRAS_BIN repo || true; fi"; };
APT::Update::Post-Invoke-Success { "if [ -x $EXTRAS_BIN ]; then $EXTRAS_BIN user || true; fi"; };
EOF
  sudo install -d -m 755 "$EXTRAS_REPO"
  [ -f "$EXTRAS_REPO/Packages" ] || sudo touch "$EXTRAS_REPO/Packages"
  # Local, root-owned folder: trusted without a signature (the .debs come from the vendors over HTTPS).
  sudo tee "$SOURCES/ubuntu-extras.sources" >/dev/null <<EOF
Types: deb
URIs: file:$EXTRAS_REPO
Suites: ./
Trusted: yes
EOF
}

phase_repos() {
  local rc=0 cn extras_pid
  setup_extras || return 1
  # The extras repo downloads/builds ~1 GB; it runs while the vendor repos are added.
  sudo "$EXTRAS_BIN" repo --force >"$LOGDIR/extras-repo.log" 2>&1 &
  extras_pid=$!

  add_repo 1password https://downloads.1password.com/linux/keys/1password.asc \
    "https://downloads.1password.com/linux/debian/$ARCH" stable main || rc=1
  # 1Password debsig policy, only read if debsig-verify is installed
  sudo install -d /etc/debsig/policies/AC2D62742012EA22 /usr/share/debsig/keyrings/AC2D62742012EA22
  curl -fsSL https://downloads.1password.com/linux/debian/debsig/1password.pol \
    | sudo tee /etc/debsig/policies/AC2D62742012EA22/1password.pol >/dev/null || rc=1
  sudo install -m 644 "$KEYRINGS/1password.gpg" /usr/share/debsig/keyrings/AC2D62742012EA22/debsig.gpg

  if ai claude-code; then
    # Same Anthropic key as Claude desktop (31DD DE24 DDFA B679 F42D 7BD2 BAA9 29FF 1A7E CACE).
    add_repo claude-code https://downloads.claude.ai/keys/claude-code.asc \
      https://downloads.claude.ai/claude-code/apt/stable stable main || rc=1
  fi
  add_repo google-cloud-sdk https://packages.cloud.google.com/apt/doc/apt-key.gpg \
    https://packages.cloud.google.com/apt cloud-sdk main || rc=1
  add_repo github-cli https://cli.github.com/packages/githubcli-archive-keyring.gpg \
    https://cli.github.com/packages stable main || rc=1
  add_repo brave-browser https://brave-browser-apt-release.s3.brave.com/brave-browser-archive-keyring.gpg \
    https://brave-browser-apt-release.s3.brave.com/ stable main || rc=1
  # Slack: its /etc/cron.daily/slack would add a second source for the same URL (one-line format)
  # plus globally trusted keys in /etc/apt/trusted.gpg.d, which conflicts with this Signed-By entry.
  # /etc/default/slack turns that off; apt updates Slack from this source.
  printf '%s\n' 'repo_add_once="false"' 'repo_reenable_on_distupgrade="false"' | sudo tee /etc/default/slack >/dev/null
  add_repo slack https://packagecloud.io/slacktechnologies/slack/gpgkey \
    https://packagecloud.io/slacktechnologies/slack/debian/ jessie main || rc=1
  add_repo opentofu https://get.opentofu.org/opentofu.gpg,https://packages.opentofu.org/opentofu/tofu/gpgkey \
    https://packages.opentofu.org/opentofu/tofu/any/ any main || rc=1

  cn=$(suite_for "https://apt.releases.hashicorp.com/dists/@CN@")
  add_repo hashicorp https://apt.releases.hashicorp.com/gpg https://apt.releases.hashicorp.com "$cn" main || rc=1
  cn=$(suite_for "https://pkg.cloudflareclient.com/dists/@CN@")
  add_repo cloudflare-warp https://pkg.cloudflareclient.com/pubkey.gpg https://pkg.cloudflareclient.com/ "$cn" main || rc=1
  # 26.04's suite exists but has no mongosh yet (Dec 2026); the noble build is static and works.
  cn=$(suite_for "https://repo.mongodb.org/apt/ubuntu/dists/@CN@/mongodb-org/8.0" multiverse mongodb-mongosh)
  add_repo mongodb-org-8.0 https://pgp.mongodb.com/server-8.0.asc \
    https://repo.mongodb.org/apt/ubuntu "$cn/mongodb-org/8.0" multiverse || rc=1
  if [ "$WITH_DOCKER" = 1 ]; then
    cn=$(suite_for "https://download.docker.com/linux/ubuntu/dists/@CN@")
    add_repo docker https://download.docker.com/linux/ubuntu/gpg https://download.docker.com/linux/ubuntu "$cn" stable || rc=1
  fi

  log "waiting for the extras repo (log: $LOGDIR/extras-repo.log)"
  wait "$extras_pid" || { warn "extras repo: some items failed"; rc=1; }
  qgrep -E '^ubuntu-extras' "$LOGDIR/extras-repo.log" && grep -E '^ubuntu-extras' "$LOGDIR/extras-repo.log" | sed 's/^/  /'
  apt_get update || rc=1
  return $rc
}

# ---------- Phase 1b: apt packages, one transaction ----------
phase_apt() {
  local p=(
    1password 1password-cli
    google-cloud-cli google-cloud-cli-gke-gcloud-auth-plugin kubectl kubectx
    brave-browser slack-desktop
    gh tofu vault mongodb-mongosh postgresql-client redis-tools screen
    wireguard-tools cloudflare-warp
    python3-gi gir1.2-gtk-4.0 gir1.2-adw-1 pkexec
    ibus-libpinyin minisign
    zsh zsh-autosuggestions zsh-syntax-highlighting
    fontconfig fonts-noto-cjk fonts-noto-color-emoji fonts-firacode
    vlc vlc-plugin-access-extra vainfo
    ffmpeg libavcodec-extra gstreamer1.0-libav gstreamer1.0-plugins-base gstreamer1.0-plugins-good
    gstreamer1.0-plugins-bad gstreamer1.0-plugins-ugly gstreamer1.0-vaapi libheif-plugin-libde265 libheif-plugin-x265
    libxcb-icccm4 libxcb-image0 libxcb-keysyms1 libxcb-render-util0 libxcb-cursor0  # moomoo: Qt xcb plugin (the app aborts without them)
  )
  # shellcheck disable=SC2207
  p+=($(extras_packages))
  ai claude-code && p+=(claude-code)
  [ "$WITH_DOCKER" = 1 ] && p+=(docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin acl)
  has_systemd && p+=(systemd-resolved)
  # VA-API hardware decode for 4K video (VLC). Only when an Intel GPU is present.
  grep -qs '^0x8086$' /sys/class/drm/card*/device/vendor && p+=(intel-media-va-driver-non-free)

  # moomoo's postinst runs update-desktop-database on this folder (as the sudo user).
  mkdir -p "$HOME/.local/share/applications"
  if ! apt_install "${p[@]}"; then
    # Finish any half-configured package so later apt calls are not blocked, then retry once.
    sudo dpkg --configure -a
    apt_install "${p[@]}" || return 1
  fi
  # moomoo's postinst opens TCP 8080 in ufw without asking. Close it again.
  if have ufw && sudo ufw status 2>/dev/null | qgrep '^8080/tcp'; then
    sudo ufw delete allow 8080/tcp >/dev/null && warn "removed the ufw rule 'allow 8080/tcp' that moomoo's installer added"
  fi

  [ "$WITH_DOCKER" = 1 ] && { docker_nonroot || return 1; }
  if [ "$WITH_STEAM" = 1 ] && ! pkg_ok steam-installer && ! pkg_ok steam-launcher; then
    printf '%s\n' 'steam steam/question select I AGREE' 'steam steam/license note ' \
      | sudo debconf-set-selections
    apt_install steam-installer || return 1
  fi
}

# Docker without sudo, now and after the next login:
#   - the docker group (permanent; takes effect at the next login),
#   - an ACL on the socket for this login session, so the rest of the setup (k3d, and the user
#     right after install) can run docker without sudo or a re-login. dockerd recreates the
#     socket on restart, which drops the ACL; by then the group applies.
docker_nonroot() {
  getent group docker >/dev/null || sudo groupadd docker || return 1
  id -nG "$USER" | qgrep -w docker || sudo usermod -aG docker "$USER" || return 1
  if ! has_systemd; then
    warn "no systemd: Docker Engine is installed but not started (container test)"
    return 0
  fi
  sudo systemctl enable --now docker.socket docker.service >/dev/null 2>&1 || return 1
  sudo setfacl -m "u:$USER:rw" /var/run/docker.sock || return 1
  docker info >/dev/null 2>&1 || { warn "docker info fails without sudo"; return 1; }
  log "docker works without sudo (group docker; socket ACL for this session)"
}

# ---------- Phase 1c: .debs that register their own apt repo ----------
# First install only; after that their own repos update them through apt.
declare -A DEB_URL=()
want_deb() { pkg_ok "$1" || DEB_URL[$1]=$2; }

phase_debs() {
  local url pkg rc=0 x
  want_deb google-chrome-stable https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb
  if ai claude-desktop; then
    url=$(curl -fsSL https://downloads.claude.ai/claude-desktop/apt/stable/dists/stable/main/binary-amd64/Packages |
          awk '/^Filename:/{print $2}' | sort -V | tail -1)
    if [ -n "$url" ]; then want_deb claude-desktop "https://downloads.claude.ai/claude-desktop/apt/stable/$url"; else rc=1; fi
  fi
  ai chatgpt && want_deb chatgpt https://persistent.oaistatic.com/codex-app-prod/linux/deb/latest/chatgpt_amd64.deb

  if [ "${#DEB_URL[@]}" -gt 0 ]; then
    log "downloading in parallel: ${!DEB_URL[*]}"
    local pids=() files=()
    for pkg in "${!DEB_URL[@]}"; do
      fetch "${DEB_URL[$pkg]}" "$DEBDIR/$pkg.deb" >"$LOGDIR/deb-$pkg.log" 2>&1 &
      pids+=("$!:$pkg")
    done
    for x in "${pids[@]}"; do
      if wait "${x%%:*}"; then files+=("$DEBDIR/${x#*:}.deb"); else warn "download failed: ${x#*:}"; rc=1; fi
    done
    [ "${#files[@]}" -gt 0 ] && { apt_get install "${files[@]}" || rc=1; }
    rm -f "${files[@]}"
  fi
  if ai claude-desktop && getent group kvm >/dev/null && ! id -nG "$USER" | qgrep -w kvm; then
    sudo usermod -aG kvm "$USER"   # Claude desktop Cowork runs a local VM
  fi
  chrome_default || rc=1
  return $rc
}

# Chrome as the default browser, without a desktop session:
#   - system: x-www-browser and gnome-www-browser alternatives (Brave also registers for them),
#   - user: ~/.config/mimeapps.list through xdg-mime (what GNOME and xdg-open read).
# Phase 4 also runs `xdg-settings set default-web-browser` when a session exists.
CHROME_MIME="x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml"
chrome_default() {
  pkg_ok google-chrome-stable || return 0
  local alt
  for alt in x-www-browser gnome-www-browser; do
    sudo update-alternatives --set "$alt" /usr/bin/google-chrome-stable >/dev/null || return 1
  done
  mkdir -p "$HOME/.config"
  # shellcheck disable=SC2086
  xdg-mime default google-chrome.desktop $CHROME_MIME || return 1
  [ "$(xdg-mime query default x-scheme-handler/https)" = google-chrome.desktop ] || return 1
  log "default browser: Google Chrome"
}

# ---------- Phase 1e: Superwhisper (dictation), starts at login ----------
# Official per-user installer: verifies SHA-256 (and minisign), installs its apt
# dependencies, enables superwhisper.service (WantedBy=graphical-session.target, so
# it starts at every login) and superwhisper-update.timer (in-app updates).
phase_superwhisper() {
  ai superwhisper || return 0
  if ! systemctl --user show-environment >/dev/null 2>&1; then
    needs "Superwhisper needs a systemd user session: run 'install.sh --only superwhisper' from a desktop terminal"
    return 0
  fi
  if ! have superwhisper && [ ! -x "$HOME/.local/bin/superwhisper" ]; then
    curl -fsSL https://tux.superwhisper.com/install.sh | sh || return 1
  fi
  systemctl --user enable superwhisper.service >/dev/null 2>&1 || true
  systemctl --user is-enabled superwhisper.service
}

# ---------- Phase 1d: user-space toolchains and AI CLIs (parallel, no apt lock) ----------
job_python() {
  if ! have uv; then
    curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh || return 1
  fi
  have cqlsh || uv tool install cqlsh || return 1
  cqlsh --version
}

job_rust() {
  if [ -x "$HOME/.cargo/bin/rustup" ]; then
    "$HOME/.cargo/bin/rustup" update stable
  else
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path --profile default
  fi
  "$HOME/.cargo/bin/rustc" --version && "$HOME/.cargo/bin/cargo" --version
}

# Node and npm come only from nvm (no apt nodejs/npm).
job_node() {
  export NVM_DIR="$HOME/.nvm"
  if [ ! -s "$NVM_DIR/nvm.sh" ]; then
    local tag
    tag=$(git ls-remote --tags --refs https://github.com/nvm-sh/nvm.git | awk -F/ '{print $3}' | grep -E '^v[0-9.]+$' | sort -V | tail -1)
    curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/$tag/install.sh" | PROFILE=/dev/null bash || return 1
  fi
  # shellcheck source=/dev/null
  . "$NVM_DIR/nvm.sh"
  nvm install --lts --latest-npm >/dev/null || return 1
  nvm alias default 'lts/*'
  nvm use default >/dev/null
  if ai gemini; then npm install -g @google/gemini-cli || return 1; fi
  node -v && npm -v
}

job_agy() {
  if ! have agy; then
    curl -fsSL https://antigravity.google/cli/install.sh | bash || return 1
    # `agy install` appends a PATH line even when ~/.local/bin is on PATH; the shell block covers it.
    local rc_file
    for rc_file in "$HOME/.bashrc" "$HOME/.zshrc" "$HOME/.profile"; do
      [ -f "$rc_file" ] || continue
      sed -i '/^# Added by Antigravity CLI installer$/,+1d' "$rc_file"
      sed -i -e :a -e '/^\n*$/{$d;N;ba' -e '}' "$rc_file"   # drop the blank lines it left at the end
    done
  fi
  # Same default Omarchy sets: alternate-screen rendering (no flicker on resize)
  local d="$HOME/.gemini/antigravity-cli" s
  s="$d/settings.json"
  mkdir -p "$d"
  [ -e "$s" ] || echo '{"altScreenMode": "always"}' >"$s"
  agy --version
}
job_grok() {
  # Unified build: grok, plus cursor-agent/agent (Cursor CLI merged into Grok Build).
  if have grok; then grok update || true; else curl -fsSL https://x.ai/cli/unified/install.sh | bash || return 1; fi
  grok --version
}
job_codex() {
  # Codex keeps itself updated after the first install.
  have codex || { curl -fsSL https://chatgpt.com/codex/install.sh | CODEX_NON_INTERACTIVE=1 sh || return 1; }
  codex --version
}
job_copilot() {
  have copilot || { curl -fsSL https://gh.io/copilot-install | PREFIX="$HOME/.local" bash || return 1; }
  copilot --version
}
job_opencode() {
  if have opencode; then opencode upgrade || true
  else curl -fsSL https://opencode.ai/v2/install | bash -s -- --no-modify-path || return 1; fi
  ln -sf "$HOME/.opencode/bin/opencode" "$HOME/.local/bin/opencode"
  opencode --version
}

phase_user() {
  bg python   job_python
  bg rust     job_rust
  bg node     job_node
  ai agy      && bg agy      job_agy
  ai grok     && bg grok     job_grok
  ai codex    && bg codex    job_codex
  ai copilot  && bg copilot  job_copilot
  ai opencode && bg opencode job_opencode
  wait_all
}

# ---------- Phase 1f: Chinese input (Simplified Pinyin, IBus, GNOME default) ----------
phase_input() {
  # dconf + gsettings pieces are part of Ubuntu Desktop; listed so the phase also works
  # over SSH, from a TTY or in a container.
  apt_install ibus-libpinyin dbus-user-session dconf-gsettings-backend gsettings-desktop-schemas libglib2.0-bin || return 1
  local cur
  cur=$(gs get org.gnome.desktop.input-sources sources) || return 1
  if [[ $cur != *libpinyin* ]]; then
    if [[ $cur == "@a(ss) []" || $cur == "[]" ]]; then
      gs set org.gnome.desktop.input-sources sources "[('xkb', 'us'), ('ibus', 'libpinyin')]" || return 1
    else
      gs set org.gnome.desktop.input-sources sources "${cur%]}, ('ibus', 'libpinyin')]" || return 1
    fi
  fi
  # Simplified characters (简体), not Traditional.
  gs set com.github.libpinyin.ibus-libpinyin.libpinyin init-simplified-chinese true || return 1
  log "Chinese input: Intelligent Pinyin (Simplified) added; switch with Super+Space"
}

# ---------- Phase 1g: fonts (before zsh: Starship and Dracula use Nerd Font glyphs) ----------
nerd_font_ok() { fc-list : family 2>/dev/null | qgrep 'JetBrainsMono Nerd Font'; }

phase_fonts() {
  # fonts-nerd-local comes from the extras repo (JetBrainsMono, FiraCode, Meslo Nerd Fonts).
  apt_install fontconfig fonts-noto-cjk fonts-noto-color-emoji fonts-firacode fonts-nerd-local || return 1
  nerd_font_ok || { sudo fc-cache -f >/dev/null; nerd_font_ok; } || { warn "JetBrainsMono Nerd Font not visible to fontconfig"; return 1; }
  # Terminals that follow the system monospace font (GNOME Terminal, Ptyxis) switch to it now.
  if has_desktop; then
    gsettings set org.gnome.desktop.interface monospace-font-name 'JetBrainsMono Nerd Font 11'
  fi
}

# ---------- Phase 2: shell (zsh default, Oh My Zsh, Dracula, Starship) ----------
phase_shell() {
  local zsh omz="$HOME/.oh-my-zsh" custom
  # Nerd Fonts first: Starship and the Dracula theme use their glyphs.
  if ! nerd_font_ok; then
    log "Nerd Font missing: installing fonts before configuring zsh"
    phase_fonts || { warn "fonts failed: not configuring zsh"; return 1; }
  fi
  apt_install zsh zsh-autosuggestions zsh-syntax-highlighting starship-bin || return 1
  zsh=$(command -v zsh)

  # Oh My Zsh, unattended: it must not chsh, start zsh, or replace an existing ~/.zshrc
  if [ ! -d "$omz" ]; then
    curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh |
      RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh -s -- --unattended || return 1
  fi
  [ -f "$HOME/.zshrc" ] || cp "$omz/templates/zshrc.zsh-template" "$HOME/.zshrc"
  custom=${ZSH_CUSTOM:-$omz/custom}

  # Dracula theme for Oh My Zsh (git; `sudo apt update` pulls it with Oh My Zsh)
  clone_or_pull https://github.com/dracula/zsh.git "$custom/themes/dracula-src" || return 1
  ln -sfn "$custom/themes/dracula-src/dracula.zsh-theme" "$custom/themes/dracula.zsh-theme"
  ln -sfn "$custom/themes/dracula-src/lib" "$custom/themes/lib"
  sed -i -E 's/^ZSH_THEME=.*/ZSH_THEME="dracula"/' "$HOME/.zshrc"
  sed -i -E 's/^plugins=\(.*\)/plugins=(git kubectl gcloud docker golang)/' "$HOME/.zshrc"
  # Oh My Zsh's own update prompt off: the apt hook updates it.
  if ! grep -q "^zstyle ':omz:update' mode" "$HOME/.zshrc"; then
    sed -i "/^ZSH_THEME=/a zstyle ':omz:update' mode disabled  # updated by 'sudo apt update' (ubuntu-extras-update)" "$HOME/.zshrc"
  fi

  mkdir -p "$HOME/.config"
  [ -f "$HOME/.config/starship.toml" ] || install -m 644 "$HERE/starship.toml" "$HOME/.config/starship.toml"

  local marker='# --- fresh-install additions ---'
  if ! grep -qF "$marker" "$HOME/.zshrc"; then
    cat >>"$HOME/.zshrc" <<'EOF'

# --- fresh-install additions ---
typeset -U path
path=("$HOME/.local/bin" $path "$HOME/go/bin")
[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"
alias k='kubectl'
alias ll='ls -la'
alias fd='fdfind'
# fzf key bindings: `fzf --zsh` (0.48+), else Ubuntu's example files (not the Oh My Zsh plugin,
# which fails when /usr/share/doc is excluded, as in minimal images).
if [[ ! -o zle || ! -t 0 ]]; then :   # no terminal: nothing to bind
elif fzf --zsh >/dev/null 2>&1; then source <(fzf --zsh)
else for f in /usr/share/doc/fzf/examples/{key-bindings,completion}.zsh; do if [ -r "$f" ]; then source "$f"; fi; done; fi
# zsh plugins from apt (zsh-autosuggestions, zsh-syntax-highlighting); syntax highlighting loads last.
[ -r /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh ] && source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh
command -v starship >/dev/null 2>&1 && eval "$(starship init zsh)"
[ -r /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ] && source /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
EOF
  fi

  # Dracula colours for the terminal profile (needs a desktop session)
  if has_desktop; then
    terminal_dracula || warn "Dracula terminal colours not applied"
  fi

  # zsh as the login shell
  if [ "$(getent passwd "$USER" | cut -d: -f7)" != "$zsh" ]; then
    sudo chsh -s "$zsh" "$USER" || return 1
    needs "log out and in once to start using zsh"
  fi
}

# ---------- Phase 3: Cloudflare WARP (Personal; the Fireflies team login is in login.sh) ----------
phase_cloudflare() {
  [ -d "$CF" ] || { warn "missing $CF"; return 1; }
  sudo install -d /usr/local/libexec
  sudo install -o root -g root -m 755 "$CF/cloudflare-manager-privileged" /usr/local/libexec/cloudflare-manager-privileged
  install -D -m 755 "$CF/cloudflare-manager" "$HOME/.local/bin/cloudflare-manager"
  install -D -m 755 "$CF/cloudflare-manager-gui" "$HOME/.local/bin/cloudflare-manager-gui"

  if ! has_systemd; then
    warn "no systemd (container?): skipping WARP ToS, wgcf registration and the tunnel test"
    return 0
  fi
  sudo systemctl enable --now systemd-resolved || return 1

  # WARP Terms of Service gate (needs warp-svc running)
  sudo systemctl start warp-svc && sleep 2
  printf 'y\n' | script -qc 'warp-cli registration show' /dev/null >/dev/null 2>&1 || true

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
        -e '/^\[Interface\]/a PostUp = resolvectl dns %i 1.1.1.1 1.0.0.1\nPostUp = resolvectl domain %i ~.' \
        wgcf-profile.conf
    fi
    # No "resolvectl revert" on down: Ubuntu 26.04's wg-quick AppArmor profile denies RevertLink,
    # which aborts wg-quick down. resolved drops the link's DNS when wg-quick deletes the interface.
    sed -i '/^PreDown = resolvectl revert/d' wgcf-profile.conf
    sudo install -o root -g root -m 600 wgcf-profile.conf /etc/wireguard/wgcf-personal.conf
  ) || return 1

  if ! ip link show wgcf-personal >/dev/null 2>&1; then
    if sudo wg-quick up wgcf-personal; then
      curl -fsS --max-time 15 https://www.cloudflare.com/cdn-cgi/trace | grep -E '^(warp|loc)=' || warn "trace check failed"
      sudo wg-quick down wgcf-personal
    else
      sudo wg-quick down wgcf-personal 2>/dev/null
      return 1
    fi
  fi
  # Personal WARP does not start at boot: start it from the WARP toggle or `cloudflare-manager connect personal`.
  sudo systemctl disable wg-quick@wgcf-personal.service || return 1
  # Resting state: warp-svc off at boot. login.sh starts it for the Fireflies team registration.
  sudo systemctl disable --now warp-svc 2>/dev/null || true
}

# Copy a bundled GNOME Shell extension into place and add its uuid to enabled-extensions.
# Compile its schema here: without gschemas.compiled the extension fails to load at startup.
# Also keep user extensions switched on, so a past crash or a stray setting cannot disable them.
install_gnome_extension() {
  local ext=$1 dest="$HOME/.local/share/gnome-shell/extensions/$1" exts
  install -d "$dest"
  cp -rf "$HERE/gnome-extension/$ext/." "$dest/"
  [ -d "$dest/schemas" ] && glib-compile-schemas "$dest/schemas"
  exts=$(gsettings get org.gnome.shell enabled-extensions)
  if [[ $exts != *"'$ext'"* ]]; then
    if [[ $exts == "@as []" || $exts == "[]" ]]; then exts="['$ext']"; else exts="${exts%]}, '$ext']"; fi
    gsettings set org.gnome.shell enabled-extensions "$exts"
  fi
  gsettings set org.gnome.shell disable-user-extensions false
}

# Omarchy-style outer gap (gaps_out = 10) from the Window Padding extension. Values are written
# explicitly, so they do not depend on the extension's defaults.
gnome_window_gaps() {
  local schemadir="$HOME/.local/share/gnome-shell/extensions/window-padding@pvlamkhtn.github.io/schemas" k
  gsettings --schemadir "$schemadir" set org.gnome.shell.extensions.window-padding enabled true
  for k in top right bottom left; do
    gsettings --schemadir "$schemadir" set org.gnome.shell.extensions.window-padding "padding-$k" 10
  done
  # Gap between tiled windows: Ubuntu's Tiling Assistant. Screen gaps stay 0 so the outer gap is not doubled.
  if gsettings list-schemas | grep -qx org.gnome.shell.extensions.tiling-assistant; then
    gsettings set org.gnome.shell.extensions.tiling-assistant window-gap 10
    gsettings set org.gnome.shell.extensions.tiling-assistant maximize-with-gap true
  fi
  # Rounded corners: visible 2 px border, also on libadwaita (GNOME) apps and maximized windows.
  local rd="$HOME/.local/share/gnome-shell/extensions/rounded-window-corners@fxgn/schemas" rk=org.gnome.shell.extensions.rounded-window-corners-reborn
  gsettings --schemadir "$rd" set $rk border-width 2
  gsettings --schemadir "$rd" set $rk skip-libadwaita-app false
  gsettings --schemadir "$rd" set $rk global-rounded-corner-settings "{'padding': <{'left': <uint32 1>, 'right': <uint32 1>, 'top': <uint32 1>, 'bottom': <uint32 1>}>, 'keepRoundedCorners': <{'maximized': <true>, 'fullscreen': <false>}>, 'borderRadius': <uint32 15>, 'smoothing': <0>, 'borderColor': <[0.5, 0.5, 0.5, 1.0]>, 'enabled': <true>}"
}

# ---------- Phase 4: desktop (GNOME) ----------
# add_keybinding <id> <name> <command> <binding>: a GNOME custom shortcut, merged into the list.
add_keybinding() {
  local path="/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/$1/" list
  local schema="org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:$path"
  list=$(gsettings get org.gnome.settings-daemon.plugins.media-keys custom-keybindings)
  if [[ $list != *"'$path'"* ]]; then
    if [[ $list == "@as []" || $list == "[]" ]]; then list="['$path']"; else list="${list%]}, '$path']"; fi
    gsettings set org.gnome.settings-daemon.plugins.media-keys custom-keybindings "$list"
  fi
  gsettings set "$schema" name "$2"
  gsettings set "$schema" command "$3"
  gsettings set "$schema" binding "$4"
}

# Dracula colours for the default terminal profile (GNOME Terminal on 24.04, Ptyxis on 25.10+).
terminal_dracula() {
  local pal="['#21222C', '#FF5555', '#50FA7B', '#F1FA8C', '#BD93F9', '#FF79C6', '#8BE9FD', '#F8F8F2', '#6272A4', '#FF6E6E', '#69FF94', '#FFFFA5', '#D6ACFF', '#FF92DF', '#A4FFFF', '#FFFFFF']"
  local id ok=1
  if have gnome-terminal; then
    id=$(gsettings get org.gnome.Terminal.ProfilesList default | tr -d "'")
    local s="org.gnome.Terminal.Legacy.Profile:/org/gnome/terminal/legacy/profiles:/:$id/"
    gsettings set "$s" use-theme-colors false &&
    gsettings set "$s" background-color '#282A36' &&
    gsettings set "$s" foreground-color '#F8F8F2' &&
    gsettings set "$s" bold-color-same-as-fg true &&
    gsettings set "$s" palette "$pal" && ok=0
  fi
  if have ptyxis; then
    id=$(gsettings get org.gnome.Ptyxis default-profile-uuid | tr -d "'")
    gsettings set "org.gnome.Ptyxis.Profile:/org/gnome/Ptyxis/Profiles/$id/" palette 'dracula' && ok=0
  fi
  return $ok
}

terminal_cmd() {
  if have ptyxis; then echo "ptyxis -x $1"
  elif have gnome-terminal; then echo "gnome-terminal -- $1"
  else echo "x-terminal-emulator -e $1"; fi
}

phase_desktop() {
  mkdir -p "$HOME/.local/share/applications"
  cat >"$HOME/.local/share/applications/cloudflare-manager-gui.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Cloudflare manager
Exec=$HOME/.local/bin/cloudflare-manager-gui
Icon=network-vpn
Terminal=false
Categories=Network;
EOF
  # Activity Monitor: btop in the terminal, as on Omarchy (SUPER + SHIFT + T below).
  mkdir -p "$HOME/.config/btop"
  [ -f "$HOME/.config/btop/btop.conf" ] || install -m 644 "$HERE/btop.conf" "$HOME/.config/btop/btop.conf"
  cat >"$HOME/.local/share/applications/activity-monitor.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Activity Monitor
Comment=See what's using the CPU, memory, disk and network
Exec=$(terminal_cmd btop)
Icon=btop
Terminal=false
Categories=System;Monitor;
EOF
  update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true

  if ! has_desktop; then
    needs "GNOME settings (natural scroll, shortcuts, default browser, night light): re-run 'install.sh --only desktop,nightlight,input,fonts,shell' from a desktop terminal"
    return 0
  fi
  gsettings set org.gnome.desktop.peripherals.touchpad natural-scroll true
  gsettings set org.gnome.desktop.peripherals.mouse natural-scroll true
  # Ambient light sensor auto-brightness makes the backlight jump on its own; keep brightness manual.
  gsettings set org.gnome.settings-daemon.plugins.power ambient-enabled false
  # Quick Settings toggles (Wi-Fi/Bluetooth area): Personal/Fireflies WARP, and time-limited
  # passwordless sudo. GNOME on Wayland only discovers a new extension after the next login;
  # the uuids are enabled now.
  local ext
  for ext in cloudflare-warp-toggle@local sudo-window-toggle@local window-padding@pvlamkhtn.github.io rounded-window-corners@fxgn; do
    install_gnome_extension "$ext"
  done
  gnome_window_gaps
  # Persist brightness + mic mute across logout/reboot, and re-check the look extensions at login.
  install -d "$HOME/.local/bin" "$HOME/.config/systemd/user"
  install -m 755 "$HERE/user-services/persist-av-state" "$HERE/user-services/extension-guard" "$HERE/user-services/accent-border" "$HOME/.local/bin/"
  install -m 644 "$HERE/user-services/persist-av-state.service" "$HERE/user-services/extension-guard.service" "$HERE/user-services/accent-border.service" "$HOME/.config/systemd/user/"
  if systemctl --user show-environment >/dev/null 2>&1; then
    systemctl --user daemon-reload
    systemctl --user enable --now persist-av-state.service
    systemctl --user enable extension-guard.service
    systemctl --user enable --now accent-border.service
  else
    needs "persist-av-state / extension-guard services: re-run 'install.sh --only desktop' from a desktop terminal"
  fi
  # Root side of the sudo toggle: the helper, and a boot unit that clears any leftover grant.
  sudo install -d /usr/local/libexec
  sudo install -o root -g root -m 755 "$HERE/sudo-window/sudo-window-privileged" /usr/local/libexec/sudo-window-privileged
  sudo install -o root -g root -m 644 "$HERE/sudo-window/sudo-window-cleanup.service" /etc/systemd/system/sudo-window-cleanup.service
  has_systemd && sudo systemctl enable sudo-window-cleanup.service
  add_keybinding cloudflare-manager "Cloudflare manager" "$HOME/.local/bin/cloudflare-manager-gui" "<Super><Alt>c"
  add_keybinding claude-code "Claude Code" "$(terminal_cmd claude)" "<Super><Shift>a"
  add_keybinding activity-monitor "Activity Monitor" "$(terminal_cmd btop)" "<Super><Shift>t"
  if pkg_ok google-chrome-stable; then
    chrome_default || warn "could not set Chrome as default browser"
    xdg-settings set default-web-browser google-chrome.desktop 2>/dev/null || warn "could not set Chrome as default browser"
  fi
}

# ---------- Phase 6: battery charge limit (80% cap, like Omarchy) ----------
# battery-limit-apply (root) writes BAT*/charge_control_end_threshold, and UPower's
# EnableChargeThreshold when supported, so GNOME's "Preserve battery health" switch agrees.
# The user runs `battery-limit on|off|once|toggle`; sudoers allows only those three helper calls.
BATTERY_SUDOERS=/etc/sudoers.d/battery-limit
phase_battery() {
  local d="$HERE/battery" tmp
  sudo install -m 755 "$d/battery-limit-apply" /usr/local/sbin/battery-limit-apply || return 1
  sudo install -m 755 "$d/battery-limit" /usr/local/bin/battery-limit || return 1
  sudo install -m 644 "$d/battery-limit.service" "$d/battery-limit-once.service" "$d/battery-limit-once.timer" \
    /etc/systemd/system/ || return 1
  tmp=$(mktemp)
  printf '%s ALL=(root) NOPASSWD: /usr/local/sbin/battery-limit-apply on, /usr/local/sbin/battery-limit-apply off, /usr/local/sbin/battery-limit-apply once\n' \
    "$USER" >"$tmp"
  if sudo visudo -cqf "$tmp"; then sudo install -o root -g root -m 440 "$tmp" "$BATTERY_SUDOERS"; else rm -f "$tmp"; return 1; fi
  rm -f "$tmp"
  # Default mode: cap at 80%. Keep a mode the user already chose.
  [ -f /var/lib/battery-limit/mode ] || { sudo mkdir -p /var/lib/battery-limit && echo on | sudo tee /var/lib/battery-limit/mode >/dev/null; }

  mkdir -p "$HOME/.local/share/applications"
  cat >"$HOME/.local/share/applications/battery-limit.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Battery Charge Limit
Comment=Toggle the 80% battery charge cap (battery-limit toggle)
Exec=/usr/local/bin/battery-limit toggle
Icon=battery
Terminal=false
Categories=Settings;System;
EOF

  if ! has_systemd; then
    warn "no systemd: battery-limit installed, services not enabled (container test)"
    return 0
  fi
  sudo systemctl daemon-reload
  sudo systemctl enable battery-limit.service battery-limit-once.timer >/dev/null 2>&1 || return 1
  sudo systemctl start battery-limit-once.timer || return 1
  if ls /sys/class/power_supply/BAT*/charge_control_end_threshold >/dev/null 2>&1; then
    sudo systemctl start battery-limit.service || return 1
    log "battery: $(battery-limit-apply status | tr '\n' ' ')"
  else
    log "battery: no battery with a charge limit here; the service applies 80% when one exists"
  fi
}

# ---------- Phase 5: night light ----------
phase_nightlight() {
  has_desktop || return 0   # reported by phase_desktop
  local c=org.gnome.settings-daemon.plugins.color
  gsettings set $c night-light-enabled true
  gsettings set $c night-light-schedule-automatic true
  gsettings set $c night-light-temperature "uint32 4000"
}

started=$(date +%s)
want base       && step "phase 0: update, base tools, GPU driver"            phase_base
want repos      && step "phase 1a: apt repos (vendor + local extras)"         phase_repos
# User-space installs need only phase 0, so they download while apt works.
if want user; then
  log "phase 1d: user toolchains and AI CLIs (in background, logs in $LOGDIR)"
  ( phase_user ) >"$LOGDIR/phase-user.log" 2>&1 &
  bg_user_pid=$!
fi
want apt          && step "phase 1b: apt packages (one transaction)"          phase_apt
want debs         && step "phase 1c: Chrome, Claude desktop, ChatGPT"         phase_debs
want superwhisper && step "phase 1e: Superwhisper (starts at login)"          phase_superwhisper
want input        && step "phase 1f: Chinese input"                           phase_input
want fonts        && step "phase 1g: fonts (Nerd Fonts, CJK, emoji)"          phase_fonts
if want user; then
  log "waiting for phase 1d (user toolchains and AI CLIs)"
  if ! wait "$bg_user_pid"; then FAILED+=("phase 1d: user toolchains"); fi
  grep -E '^(.\[1;3[34]m)?(==>|!!)' "$LOGDIR/phase-user.log" | sed 's/^/  /'
  grep -q 'failed:' "$LOGDIR/phase-user.log" && FAILED+=("phase 1d: see $LOGDIR/phase-user.log")
fi
want shell      && step "phase 2: zsh, Oh My Zsh, Dracula, Starship"          phase_shell
want cloudflare && step "phase 3: Cloudflare WARP (Personal)"                 phase_cloudflare
want desktop    && step "phase 4: GNOME desktop"                              phase_desktop
want nightlight && step "phase 5: night light"                                phase_nightlight
want battery    && step "phase 6: battery charge limit (80% cap)"             phase_battery

log "elapsed: $(( $(date +%s) - started ))s"
needs "log out and in (or reboot) for new groups, the zsh login shell, input methods and the GPU driver"
needs "run ./login.sh for gcloud, Kubernetes, WARP (Fireflies team), GitHub, 1Password and the AI CLIs"
summary
