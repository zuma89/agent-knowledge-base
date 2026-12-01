#!/usr/bin/env bash
# Shared helpers for the CachyOS fresh-install scripts. Source this file; do not run it.

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
KB=$(dirname "$HERE")
export KB HERE
export PATH="$HOME/.local/bin:/home/linuxbrew/.linuxbrew/bin:/home/linuxbrew/.linuxbrew/share/google-cloud-sdk/bin:$PATH"

SUDOERS_FILE=/etc/sudoers.d/90-claude-bootstrap

FAILED=()
NEEDS=()

log()   { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn()  { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }
needs() { NEEDS+=("$*"); warn "needs you: $*"; }

# step <name> <command...>: run, record failure, keep going.
step() {
  local name=$1
  shift
  log "$name"
  if ! "$@"; then
    FAILED+=("$name")
    warn "failed: $name"
  fi
}

require_user() {
  if [ "$(id -u)" -eq 0 ]; then
    echo "Run as your normal user, not root." >&2
    exit 1
  fi
}

require_sudo() {
  if ! sudo -n true 2>/dev/null; then
    echo "Passwordless sudo is not set up. Run bootstrap.sh first." >&2
    exit 1
  fi
}

# pkg <name>...: repo first (pacman), AUR second (paru). Skips installed packages.
# Set AUR_REVIEW=1 to be prompted with the PKGBUILD instead of skipping review.
pkg() {
  local p rc=0
  local review=(--skipreview)
  [ "${AUR_REVIEW:-0}" = 1 ] && review=()
  for p in "$@"; do
    if pacman -Qi "$p" >/dev/null 2>&1; then
      continue
    fi
    if sudo pacman -S --needed --noconfirm "$p"; then
      continue
    fi
    if command -v paru >/dev/null 2>&1 && paru -S --needed --noconfirm "${review[@]}" "$p"; then
      continue
    fi
    warn "could not install $p"
    rc=1
  done
  return $rc
}

summary() {
  echo
  if [ "${#FAILED[@]}" -eq 0 ]; then
    log "All steps ran without error."
  else
    warn "Failed steps:"
    printf '  - %s\n' "${FAILED[@]}" >&2
  fi
  if [ "${#NEEDS[@]}" -gt 0 ]; then
    warn "Needs you:"
    printf '  - %s\n' "${NEEDS[@]}" >&2
  fi
  [ "${#FAILED[@]}" -eq 0 ]
}
