#!/usr/bin/env bash
# Phase 7. Read-only checks. Exits non-zero if any check fails.
# Checks that need a booted desktop or a login are reported as "skip" when those are absent.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export NVM_DIR="$HOME/.nvm"
# shellcheck source=/dev/null
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"

pass=0
fail=0
skipped=0
check() {
  local name=$1
  shift
  if "$@" >/dev/null 2>&1; then
    printf '  ok    %s\n' "$name"; pass=$((pass + 1))
  else
    printf '  FAIL  %s\n' "$name"; fail=$((fail + 1))
  fi
}
skip() { printf '  skip  %s\n' "$1"; skipped=$((skipped + 1)); }
enabled() { [ "$(systemctl is-enabled "$1" 2>/dev/null)" = "$2" ]; }
ver() { printf '        %-16s %s\n' "$1" "$("${@:2}" 2>&1 | head -1)"; }

log "System ($PRETTY_NAME, $CODENAME)"
if has_systemd; then
  check "no failed units" sh -c '[ "$(systemctl --failed --no-legend | wc -l)" -eq 0 ]'
else
  skip "systemd checks (no systemd)"
fi
check "apt update is clean" sh -c '! sudo apt-get update 2>&1 | grep -E "^(W|E):"'

log "apt packages"
for p in 1password 1password-cli google-cloud-cli google-cloud-cli-gke-gcloud-auth-plugin kubectl kubectx gh \
         tofu vault mongodb-mongosh postgresql-client redis-tools screen wireguard-tools cloudflare-warp \
         python3-gi gir1.2-adw-1 ibus-libpinyin minisign google-chrome-stable brave-browser slack-desktop \
         zsh zsh-autosuggestions zsh-syntax-highlighting vlc vlc-plugin-access-extra \
         ffmpeg libavcodec-extra gstreamer1.0-libav gstreamer1.0-plugins-bad gstreamer1.0-plugins-ugly gstreamer1.0-vaapi; do
  check "dpkg: $p" pkg_ok "$p"
done

log "Extras repo (apps without a vendor apt repo, updated by apt update && apt upgrade)"
check "ubuntu-extras-update installed"   test -x /usr/local/sbin/ubuntu-extras-update
check "apt hook 99ubuntu-extras"         grep -q 'ubuntu-extras-update repo' /etc/apt/apt.conf.d/99ubuntu-extras
check "extras source registered"         grep -q 'file:/var/lib/ubuntu-extras/repo' /etc/apt/sources.list.d/ubuntu-extras.sources
check "extras repo has Release"          test -s /var/lib/ubuntu-extras/repo/Release
for p in mongodb-compass elasticvue moomoo wechat zoom go-official terragrunt-bin wgcf-bin caligula-bin starship-bin fonts-nerd-local k3d-bin; do
  check "dpkg: $p (extras)" pkg_ok "$p"
  check "apt tracks $p from extras" sh -c "apt-cache policy $p | grep -q /var/lib/ubuntu-extras/repo"
done
check "extras packages all current"      sh -c '/usr/local/sbin/ubuntu-extras-update status | awk "\$2 != \$4 {bad=1} END {exit bad}"'
check "apt upgrade has nothing pending"  sh -c '[ -z "$(apt-get -s upgrade 2>/dev/null | grep "^Inst ")" ]'

log "Commands"
for c in gcloud gke-gcloud-auth-plugin kubectl kubens kubectx op gh tofu terragrunt vault mongosh psql redis-cli \
         rustc cargo caligula wgcf wg warp-cli cloudflare-manager uv cqlsh node npm screen starship go minisign docker k3d; do
  check "command: $c" have "$c"
done

log "Node (nvm only)"
check "node from nvm"            sh -c 'case "$(command -v node)" in "$HOME"/.nvm/*) ;; *) exit 1 ;; esac'
check "npm from nvm"             sh -c 'case "$(command -v npm)" in "$HOME"/.nvm/*) ;; *) exit 1 ;; esac'
check "no apt nodejs/npm"        sh -c '! dpkg -l nodejs npm 2>/dev/null | grep -q "^ii"'
check "nvm default is LTS"       sh -c '. "$HOME/.nvm/nvm.sh" && nvm alias default | grep -q "lts/"'

log "Slack"
check "command: slack"                    have slack
check "apt tracks Slack from its repo"    sh -c 'apt-cache policy slack-desktop | grep -q packagecloud.io/slacktechnologies'
check "Slack cron adds no second source"  sh -c '[ ! -e /etc/apt/sources.list.d/slack.list ] && [ ! -e /etc/apt/trusted.gpg.d/slack-desktop.gpg ] && [ ! -e /etc/apt/trusted.gpg.d/packagecloud.gpg ] && grep -q "repo_add_once=\"false\"" /etc/default/slack'

log "Activity Monitor (btop)"
check "command: btop"                have btop
check "btop.conf uses Dracula"       grep -q '^color_theme = "dracula"' "$HOME/.config/btop/btop.conf"
check "Activity Monitor app entry"   grep -q '^Exec=.*btop' "$HOME/.local/share/applications/activity-monitor.desktop"

log "Default browser"
check "x-www-browser is Chrome"     sh -c '[ "$(readlink -f /etc/alternatives/x-www-browser)" = "$(readlink -f /usr/bin/google-chrome-stable)" ]'
check "gnome-www-browser is Chrome" sh -c '[ "$(readlink -f /etc/alternatives/gnome-www-browser)" = "$(readlink -f /usr/bin/google-chrome-stable)" ]'
for m in x-scheme-handler/http x-scheme-handler/https text/html; do
  check "xdg-mime $m: Chrome" sh -c "[ \"\$(xdg-mime query default $m)\" = google-chrome.desktop ]"
done

log "Docker without sudo"
check "user in docker group"     sh -c 'getent group docker | cut -d: -f4 | tr , "\n" | grep -qx "$USER"'
if has_systemd; then
  check "docker service enabled"  systemctl is-enabled docker.service
  check "docker info without sudo" sh -c 'docker info >/dev/null 2>&1'
else
  skip "docker daemon (no systemd)"
fi
check "k3d runs"                 k3d version

log "Go"
check "go from go-official"      sh -c '[ "$(readlink -f "$(command -v go)")" = /usr/lib/go-official/bin/go ]'
check "go builds hello world"    sh -c 'd=$(mktemp -d) && cd "$d" && printf "package main\nfunc main(){println(1)}\n" >m.go && go run m.go; r=$?; rm -rf "$d"; exit $r'
check "no apt golang"            sh -c '! dpkg -l "golang-go" 2>/dev/null | grep -q "^ii"'

log "AI apps"
for c in claude agy grok cursor-agent codex copilot opencode; do check "cli: $c" have "$c"; done
check "Claude Code from Anthropic apt repo" sh -c 'pkg_ok() { dpkg-query -W -f="\${Status}" "$1" 2>/dev/null | grep -q "ok installed"; }; pkg_ok claude-code && [ "$(command -v claude)" = /usr/bin/claude ]'
for p in claude-desktop chatgpt antigravity openmausbot cursor; do check "dpkg: $p" pkg_ok "$p"; done
check "Claude desktop apt repo registered" sh -c 'grep -rqs downloads.claude.ai/claude-desktop /etc/apt/sources.list.d/'
check "ChatGPT apt repo registered" sh -c 'grep -rqs persistent.oaistatic.com /etc/apt/sources.list.d/'
if systemctl --user show-environment >/dev/null 2>&1; then
  check "Superwhisper installed"            test -x "$HOME/.local/bin/superwhisper"
  check "Superwhisper starts at login"      systemctl --user is-enabled superwhisper.service
  check "Superwhisper update timer"         systemctl --user is-enabled superwhisper-update.timer
else
  skip "Superwhisper (no systemd user session; install from a desktop terminal)"
fi

log "Versions"
for c in claude agy grok codex copilot opencode; do have "$c" && ver "$c" "$c" --version; done
for p in claude-desktop chatgpt antigravity openmausbot cursor; do pkg_ok "$p" && ver "$p" pkg_ver "$p"; done
ver node node -v; ver go go version; ver rustc rustc --version; ver tofu tofu version; ver terragrunt terragrunt --version
ver vault vault version; ver mongosh mongosh --version; ver psql psql --version; ver kubectl kubectl version --client

log "Shell and fonts"
check "login shell is zsh"           sh -c '[ "$(getent passwd "$USER" | cut -d: -f7)" = "$(command -v zsh)" ]'
check "Oh My Zsh installed"          test -f "$HOME/.oh-my-zsh/oh-my-zsh.sh"
check "ZSH_THEME=dracula"            grep -q '^ZSH_THEME="dracula"' "$HOME/.zshrc"
check "Dracula theme present"        test -e "$HOME/.oh-my-zsh/custom/themes/dracula.zsh-theme"
check "zshrc block appears once"     sh -c '[ "$(grep -cF "# --- fresh-install additions ---" "$HOME/.zshrc")" -eq 1 ]'
check "starship + Dracula palette"   sh -c 'command -v starship && grep -q "palette = \"dracula\"" "$HOME/.config/starship.toml"'
check "zsh finds tools"              zsh -ic 'command -v claude kubectl node cargo go starship agy grok >/dev/null'
check "zsh plugins load (apt)"       zsh -ic '(( $+functions[_zsh_autosuggest_start] )) && (( $+functions[_zsh_highlight] ))'
check "zsh starts without errors"    sh -c '[ -z "$(zsh -ic exit 2>&1)" ]'
check "JetBrainsMono Nerd Font"      sh -c 'fc-list | grep -q "JetBrainsMono Nerd Font"'
check "Noto CJK and emoji fonts"     sh -c 'fc-list | grep -q "Noto Sans CJK" && fc-list | grep -q "Noto Color Emoji"'

log "Cloudflare"
check "privileged helper root-owned 755" sh -c '[ "$(stat -c "%U:%a" /usr/local/libexec/cloudflare-manager-privileged)" = root:755 ]'
if has_systemd; then
  check "systemd-resolved active"        systemctl is-active systemd-resolved
  check "wg-quick@wgcf-personal disabled" enabled wg-quick@wgcf-personal disabled
  check "warp-svc disabled at boot"      enabled warp-svc disabled
  check "cloudflare-manager status"      cloudflare-manager status
else
  skip "WARP service checks (no systemd)"
fi

log "Kubernetes (after login.sh)"
if [ -n "$(kubectl config get-contexts -o name 2>/dev/null)" ]; then
  check "context fireflies-ai-staging" sh -c '[ "$(kubectl config current-context)" = fireflies-ai-staging ]'
else
  skip "no kube contexts yet (run login.sh)"
fi

log "Chinese input (Simplified Pinyin)"
check "pinyin input source"          sh -c 'gs() { if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then gsettings "$@"; else dbus-run-session -- gsettings "$@" 2>/dev/null; fi; }; gs get org.gnome.desktop.input-sources sources | grep -q "(.ibus., .libpinyin.)"'
check "pinyin set to Simplified"     sh -c 'gs() { if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then gsettings "$@"; else dbus-run-session -- gsettings "$@" 2>/dev/null; fi; }; [ "$(gs get com.github.libpinyin.ibus-libpinyin.libpinyin init-simplified-chinese)" = true ]'
check "Chinese font (Noto CJK SC)"   sh -c 'fc-list :lang=zh-cn family | grep -q "Noto Sans CJK SC"'

log "Battery charge limit (80% cap)"
check "battery-limit commands"       sh -c 'test -x /usr/local/sbin/battery-limit-apply && test -x /usr/local/bin/battery-limit'
check "battery sudoers rule valid"   sudo visudo -cqf /etc/sudoers.d/battery-limit
check "battery sudoers is narrow"    sh -c 'sudo cat /etc/sudoers.d/battery-limit | grep -q "battery-limit-apply on, /usr/local/sbin/battery-limit-apply off, /usr/local/sbin/battery-limit-apply once$"'
check "battery app entry"            grep -q '^Exec=/usr/local/bin/battery-limit toggle' "$HOME/.local/share/applications/battery-limit.desktop"
# Logic test against a fake sysfs (a container has no battery): on, off, once, then back to on when full.
check "battery logic (fake sysfs)"   sh -c 't=$(mktemp -d) && mkdir -p "$t/s/BAT0" && echo 100 >"$t/s/BAT0/charge_control_end_threshold" && echo Charging >"$t/s/BAT0/status" && echo 50 >"$t/s/BAT0/capacity" &&
  a() { BATTERY_SYSFS="$t/s" BATTERY_STATE="$t/st" /usr/local/sbin/battery-limit-apply "$@"; } && f="$t/s/BAT0/charge_control_end_threshold" &&
  a boot && [ "$(cat "$f")" = 80 ] && a off && [ "$(cat "$f")" = 100 ] && a once && a check && [ "$(cat "$f")" = 100 ] &&
  echo Full >"$t/s/BAT0/status" && a check && [ "$(cat "$f")" = 80 ] && [ "$(cat "$t/st/mode")" = on ]; r=$?; rm -rf "$t"; exit $r'
if has_systemd; then
  check "battery-limit.service enabled" systemctl is-enabled battery-limit.service
  check "battery once-timer active"     systemctl is-active battery-limit-once.timer
  if ls /sys/class/power_supply/BAT*/charge_control_end_threshold >/dev/null 2>&1; then
    check "battery threshold matches mode" sh -c 'm=$(cat /var/lib/battery-limit/mode); e=$(cat /sys/class/power_supply/BAT*/charge_control_end_threshold | head -1); { [ "$m" = on ] && [ "$e" = 80 ]; } || { [ "$m" != on ] && [ "$e" = 100 ]; }'
  else
    skip "battery threshold (no battery with charge_control_end_threshold)"
  fi
else
  skip "battery services (no systemd)"
fi

log "Desktop"
check "Cloudflare launcher" test -f "$HOME/.local/share/applications/cloudflare-manager-gui.desktop"
if has_desktop; then
  check "natural scroll (touchpad)" sh -c '[ "$(gsettings get org.gnome.desktop.peripherals.touchpad natural-scroll)" = true ]'
  check "night light 4000 K"        sh -c '[ "$(gsettings get org.gnome.settings-daemon.plugins.color night-light-temperature)" = "uint32 4000" ]'
  check "monospace font is Nerd Font" sh -c 'gsettings get org.gnome.desktop.interface monospace-font-name | grep -q "Nerd Font"'
  check "Super+Alt+C shortcut"      sh -c 'gsettings get org.gnome.settings-daemon.plugins.media-keys custom-keybindings | grep -q cloudflare-manager'
  W=window-padding@pvlamkhtn.github.io
  check "window gap extension files + compiled schema" test -s "$HOME/.local/share/gnome-shell/extensions/$W/schemas/gschemas.compiled" -a -s "$HOME/.local/share/gnome-shell/extensions/$W/extension.js"
  check "window gap extension enabled" sh -c "gsettings get org.gnome.shell enabled-extensions | grep -q \"'$W'\""
  check "user extensions not disabled" sh -c '[ "$(gsettings get org.gnome.shell disable-user-extensions)" = false ]'
  check "window gap is 10 px"       sh -c "d=\$HOME/.local/share/gnome-shell/extensions/$W/schemas; for k in top right bottom left; do [ \"\$(gsettings --schemadir \$d get org.gnome.shell.extensions.window-padding padding-\$k)\" = 10 ] || exit 1; done"
  R=rounded-window-corners@fxgn
  check "rounded corners extension files + compiled schema" test -s "$HOME/.local/share/gnome-shell/extensions/$R/schemas/gschemas.compiled" -a -s "$HOME/.local/share/gnome-shell/extensions/$R/extension.js"
  check "rounded corners extension enabled" sh -c "gsettings get org.gnome.shell enabled-extensions | grep -q \"'$R'\""
  if gsettings list-schemas | grep -qx org.gnome.shell.extensions.tiling-assistant; then
    check "tiled window gap is 10 px" sh -c '[ "$(gsettings get org.gnome.shell.extensions.tiling-assistant window-gap)" = 10 ]'
  else
    skip "tiled window gap (Tiling Assistant not installed)"
  fi
  check "brightness/mic-mute service enabled" sh -c 'systemctl --user is-enabled persist-av-state.service >/dev/null'
  check "brightness/mic-mute service running" sh -c 'systemctl --user is-active persist-av-state.service >/dev/null'
  check "accent border service running"    sh -c 'systemctl --user is-active accent-border.service >/dev/null'
  check "extension guard enabled"             sh -c 'systemctl --user is-enabled extension-guard.service >/dev/null'
  # A new extension loads only after the next login. Once the shell knows it, it must not be in ERROR.
  if gnome-extensions info "$W" >/dev/null 2>&1; then
    check "window gap extension active" sh -c "gnome-extensions info $W | grep -q 'State: ACTIVE'"
    check "rounded corners extension active" sh -c "gnome-extensions info $R | grep -q 'State: ACTIVE'"
  else
    skip "window gap extension state (log out and in once, then re-run verify.sh)"
  fi
else
  skip "GNOME settings (no desktop session)"
fi

echo
echo "passed: $pass  failed: $fail  skipped: $skipped"
[ "$fail" -eq 0 ]
