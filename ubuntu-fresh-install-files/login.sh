#!/usr/bin/env bash
# Phase 6. The only part that needs you: browser logins. Run it in a terminal.
# Each login is skipped if it is already done, so it is safe to re-run.
#
# Usage: login.sh [--only gcloud,kube,warp,github,op,ai]
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_user

only=""
[ "${1:-}" = "--only" ] && only=",${2:-},"
want() { [ -z "$only" ] || [[ $only == *",$1,"* ]]; }

# ---------- 6.1 gcloud and Kubernetes ----------
gcloud_login() {
  have gcloud || { warn "gcloud missing: run install.sh first"; return 1; }
  if [ -z "$(gcloud auth list --filter=status:ACTIVE --format='value(account)' 2>/dev/null)" ]; then
    gcloud auth login --no-launch-browser || return 1
  fi
  gcloud config set project fireflies-ai >/dev/null
}

# add_cluster <cluster> <project> <context-name> [extra get-credentials flags]
add_cluster() {
  local cluster=$1 project=$2 ctx=$3
  shift 3
  kubectl config get-contexts -o name 2>/dev/null | qgrep -x "$ctx" && return 0
  gcloud container clusters get-credentials "$cluster" --region us-central1 --project "$project" "$@" || return 1
  kubectl config rename-context "gke_${project}_us-central1_${cluster}" "$ctx"
}

kube_contexts() {
  local rc=0
  add_cluster staging    staging-fireflies     fireflies-ai-staging || rc=1
  # production: the IP endpoint is blocked from this network, use the DNS endpoint
  add_cluster production fireflies-ai          fireflies-ai-production --dns-endpoint || rc=1
  add_cluster monitoring k8s-monitor-lifecycle fireflies-ai-monitoring-lifecycle || rc=1
  add_cluster cicd       fireflies-ai-ci-cd    fireflies-ai-cicd || rc=1
  # get-credentials switches the current context: always reset to staging
  kubectl config use-context fireflies-ai-staging || rc=1
  return $rc
}

# ---------- 6.2 WARP for Fireflies ----------
warp_fireflies() {
  have warp-cli || { warn "warp-cli missing"; return 1; }
  sudo systemctl start warp-svc && sleep 2
  if ! warp-cli --accept-tos registration show 2>/dev/null | qgrep -i 'team'; then
    warp-cli --accept-tos registration new firefliesai || return 1
  fi
  warp-cli connect && sleep 3 && warp-cli status
  warp-cli disconnect
  sudo systemctl disable --now warp-svc 2>/dev/null || true
  # Resting state: Personal on
  cloudflare-manager connect personal && cloudflare-manager status
}

# ---------- 6.3 GitHub (gh, SSH key, packages scope) ----------
github() {
  have gh || { warn "gh missing"; return 1; }
  gh auth status >/dev/null 2>&1 || gh auth login --hostname github.com --git-protocol ssh --web || return 1
  gh auth refresh -h github.com -s read:packages || return 1
  if [ ! -f "$HOME/.ssh/id_ed25519" ]; then
    ssh-keygen -t ed25519 -C "$USER@$(hostname)" -f "$HOME/.ssh/id_ed25519" || return 1
    gh ssh-key add "$HOME/.ssh/id_ed25519.pub" --title "$(hostname)" || return 1
  fi
}

# ---------- 6.4 1Password CLI ----------
onepassword() {
  have op || { warn "op missing"; return 1; }
  [ -n "$(op account list 2>/dev/null)" ] || op account add || return 1
}

# ---------- 6.5 AI CLIs ----------
# Each opens a browser or prints a device code. Answer n to skip one.
ai_logins() {
  local entry cmd name ans
  for entry in "claude:claude auth login" "agy:agy" "grok:grok login" "codex:codex login" \
               "copilot:copilot" "opencode:opencode auth login" "gemini:gemini"; do
    name=${entry%%:*}
    cmd=${entry#*:}
    have "$name" || continue
    read -r -p "Sign in to $name now ($cmd)? [y/N] " ans
    [[ $ans == [yY]* ]] || continue
    $cmd || warn "$name sign-in exited non-zero"
  done
}

want gcloud && step "gcloud login"         gcloud_login
want kube   && step "kubernetes contexts"  kube_contexts
want warp   && step "WARP for Fireflies"   warp_fireflies
want github && step "GitHub"               github
want op     && step "1Password CLI"        onepassword
want ai     && step "AI CLI sign-ins"      ai_logins

needs "app sign-ins from the launcher: 1Password, Claude, ChatGPT, Antigravity, OpenMausBot, Superwhisper (sign in, pick Offline or Cloud, allow the microphone), Steam, WeChat, moomoo"
summary
