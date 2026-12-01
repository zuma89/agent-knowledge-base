#!/usr/bin/env bash
# Phase 6. The only part that needs you: browser logins. Run in a terminal, not
# non-interactively. Each login is skipped if it is already done, so it is safe to re-run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_user
require_sudo

command -v gcloud >/dev/null 2>&1 || { echo "gcloud missing: run install.sh first." >&2; exit 1; }

# ---------- 6.1 gcloud and Kubernetes ----------
gcloud_login() {
  if [ -z "$(gcloud auth list --filter=status:ACTIVE --format='value(account)' 2>/dev/null)" ]; then
    gcloud auth login --no-launch-browser || return 1
  fi
  gcloud config set project fireflies-ai >/dev/null
}

# add_cluster <cluster> <project> <context-name>
add_cluster() {
  local cluster=$1 project=$2 ctx=$3
  kubectl config get-contexts -o name | grep -qx "$ctx" && return 0
  gcloud container clusters get-credentials "$cluster" --region us-central1 --project "$project" || return 1
  kubectl config rename-context "gke_${project}_us-central1_${cluster}" "$ctx"
}

kube_contexts() {
  add_cluster staging    staging-fireflies     fireflies-ai-staging
  add_cluster production fireflies-ai          fireflies-ai-production
  add_cluster monitoring k8s-monitor-lifecycle fireflies-ai-monitoring-lifecycle
  add_cluster cicd       fireflies-ai-ci-cd    fireflies-ai-cicd
  # get-credentials switches the current context: always reset to staging
  kubectl config use-context fireflies-ai-staging
}

# ---------- 6.2 WARP for Fireflies ----------
warp_fireflies() {
  command -v warp-cli >/dev/null 2>&1 || { warn "warp-cli missing"; return 1; }
  sudo systemctl start warp-svc && sleep 2
  if ! warp-cli --accept-tos registration show 2>/dev/null | grep -qi 'team'; then
    warp-cli --accept-tos registration new firefliesai || return 1
  fi
  warp-cli connect && sleep 3 && warp-cli status
  warp-cli disconnect
  sudo systemctl disable --now warp-svc 2>/dev/null || true
  # Resting state: Personal on
  cloudflare-manager connect personal && cloudflare-manager status
}

# ---------- 6.3 1Password ----------
onepassword() {
  command -v op >/dev/null 2>&1 || { warn "op missing"; return 1; }
  op account list >/dev/null 2>&1 && [ -n "$(op account list 2>/dev/null)" ] || op signin
}

step "gcloud login"            gcloud_login
step "kubernetes contexts"     kube_contexts
step "WARP for Fireflies"      warp_fireflies
step "1Password CLI"           onepassword

needs "app sign-ins from the launcher: 1Password, Steam, WeChat, moomoo, Fireflies"
summary
