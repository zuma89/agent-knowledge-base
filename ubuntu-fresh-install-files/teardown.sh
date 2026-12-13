#!/usr/bin/env bash
# Phase 8. Removes the passwordless sudo grant created by bootstrap.sh.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

log "Removing $SUDOERS_FILE"
sudo -n rm -f "$SUDOERS_FILE" 2>/dev/null || sudo rm -f "$SUDOERS_FILE"
if sudo -n true 2>/dev/null; then
  warn "passwordless sudo is still active (another rule grants it)"
  exit 1
fi
log "passwordless sudo removed"
