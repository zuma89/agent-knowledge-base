#!/usr/bin/env bash
# Phase 7. Read-only checks. Exits non-zero if any check fails.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

pass=0
fail=0
check() {
  local name=$1
  shift
  if "$@" >/dev/null 2>&1; then
    printf '  ok    %s\n' "$name"
    pass=$((pass + 1))
  else
    printf '  FAIL  %s\n' "$name"
    fail=$((fail + 1))
  fi
}

have()    { command -v "$1" >/dev/null 2>&1; }
enabled() { [ "$(systemctl is-enabled "$1" 2>/dev/null)" = "$2" ]; }

log "System"
check "no failed units"                 sh -c '[ "$(systemctl --failed --no-legend | wc -l)" -eq 0 ]'

log "Packages"
for p in 1password 1password-cli wechat-bin kubectl kubectx mongodb-compass-bin steam wgcf \
         wireguard-tools cloudflare-warp-bin moomoo elasticvue-bin mongosh-bin fcitx5-chinese-addons; do
  check "pacman: $p" pacman -Qi "$p"
done
for c in gcloud gke-gcloud-auth-plugin kubectl kubens op cqlsh tofu terragrunt vault mongosh psql \
         redis-cli rustc cargo caligula cloudflare-manager warp-cli uv; do
  check "command: $c" have "$c"
done
check "brew cask gcloud-cli"            brew list --cask gcloud-cli
check "google-cloud-cli-lite absent"    sh -c '! pacman -Qi google-cloud-cli-lite'

log "Shell and input"
check "bashrc block"                    grep -qF '# --- fresh-install additions ---' "$HOME/.bashrc"
check "fcitx env in /etc/environment"   grep -q '^XMODIFIERS=@im=fcitx' /etc/environment
check "fcitx5 profile has pinyin"       grep -q 'pinyin' "$HOME/.config/fcitx5/profile"

log "Cloudflare"
check "systemd-resolved active"         systemctl is-active systemd-resolved
check "wg-quick@wgcf-personal enabled"  enabled wg-quick@wgcf-personal enabled
check "warp-svc disabled at boot"       enabled warp-svc disabled
check "cloudflare-manager status"       cloudflare-manager status

log "Kubernetes (after login.sh)"
check "context fireflies-ai-staging"    sh -c '[ "$(kubectl config current-context)" = fireflies-ai-staging ]'

log "Desktop"
check "Cloudflare launcher"             test -f "$HOME/.local/share/applications/cloudflare-manager-gui.desktop"
check "night light 4000 K"              sh -c '[ "$(kreadconfig6 --file kwinrc --group NightColor --key NightTemperature)" = 4000 ]'
if [ -f "$HOME/Applications/Fireflies.AppImage" ]; then
  check "Fireflies autostart"           test -f "$HOME/.config/autostart/fireflies.desktop"
fi

echo
echo "passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]
