#!/usr/bin/env bash
# Phase B. Grants temporary passwordless sudo and installs Claude Code.
# Prompts for your sudo password once. Undo with teardown.sh.
#
# Usage: bootstrap.sh [--no-claude]
set -euo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_user

install_claude=1
[ "${1:-}" = "--no-claude" ] && install_claude=0

log "Granting passwordless sudo via $SUDOERS_FILE (temporary; teardown.sh removes it)"
tmp=$(mktemp)
echo "$USER ALL=(ALL) NOPASSWD: ALL" > "$tmp"
sudo visudo -cf "$tmp"
sudo install -o root -g root -m 440 "$tmp" "$SUDOERS_FILE"
rm -f "$tmp"
sudo -n true && log "passwordless sudo works"

log "Installing base tools"
sudo pacman -S --needed --noconfirm git curl openssh

if [ "$install_claude" -eq 1 ]; then
  if command -v claude >/dev/null 2>&1; then
    log "Claude Code already installed: $(claude --version)"
  else
    log "Installing Claude Code (native installer)"
    curl -fsSL https://claude.ai/install.sh | bash
    claude --version
  fi
  echo
  echo "Claude Code needs a browser login once: run 'claude' and follow the prompt."
fi

echo
echo "Next: ./install.sh   (or ./run-all.sh)"
