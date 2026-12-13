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
echo "$USER ALL=(ALL) NOPASSWD: ALL" >"$tmp"
sudo visudo -cf "$tmp"
sudo install -o root -g root -m 440 "$tmp" "$SUDOERS_FILE"
rm -f "$tmp"
sudo -n true && log "passwordless sudo works"

log "Installing base tools"
apt_get update
apt_get install git curl ca-certificates gnupg openssh-client

if [ "$install_claude" -eq 1 ]; then
  if have claude; then
    log "Claude Code already installed: $(claude --version)"
  else
    # Anthropic's apt repo, so `apt upgrade` updates it (key fingerprint 31DD DE24 DDFA B679 F42D 7BD2 BAA9 29FF 1A7E CACE)
    log "Installing Claude Code from Anthropic's apt repo"
    add_repo claude-code https://downloads.claude.ai/keys/claude-code.asc \
      https://downloads.claude.ai/claude-code/apt/stable stable main
    apt_get update
    apt_get install claude-code
    claude --version
  fi
  echo
  echo "Claude Code needs a browser login once: run 'claude' and follow the prompt."
fi

echo
echo "Next: claude \"\$(cat agent-prompt.txt)\"   (Claude runs the setup; see CLAUDE.md)"
echo "  or: ./run-all.sh                        (run it yourself)"
