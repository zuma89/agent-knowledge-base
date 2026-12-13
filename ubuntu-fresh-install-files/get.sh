#!/usr/bin/env bash
# One-command start for an agent-driven Ubuntu setup. On a fresh Ubuntu desktop, in a Terminal:
#
#   curl -fsSL https://raw.githubusercontent.com/zuma89/agent-knowledge-base/main/ubuntu-fresh-install-files/get.sh | bash
#
# 1. Installs git and clones (or updates) this repo to ~/Documents/Github/agent-knowledge-base.
# 2. Runs bootstrap.sh: asks your sudo password once, grants temporary passwordless sudo
#    (teardown.sh removes it), installs Claude Code from Anthropic's apt repo.
# 3. Starts Claude Code in ubuntu-fresh-install-files with the setup prompt. Sign in to Claude
#    when asked; Claude then runs the rest (see CLAUDE.md in that folder).
#
# Env: BRANCH (default main), DEST (clone path), NO_AGENT=1 (stop after bootstrap).
set -euo pipefail

main() {
  local repo=${REPO_URL:-https://github.com/zuma89/agent-knowledge-base.git}
  local branch=${BRANCH:-main}
  local dest=${DEST:-$HOME/Documents/Github/agent-knowledge-base}
  local tty=/dev/null
  # Piped into bash, stdin is this script: give child commands the terminal (or nothing) instead.
  if [ -t 1 ] && { : </dev/tty; } 2>/dev/null; then tty=/dev/tty; fi

  [ "$(id -u)" -ne 0 ] || { echo "Run this as your normal user, not root." >&2; exit 1; }
  grep -q '^ID=ubuntu' /etc/os-release || echo "warning: this is not Ubuntu; the scripts target Ubuntu 24.04 and 26.04" >&2

  if ! command -v git >/dev/null 2>&1; then
    echo "==> Installing git (sudo asks for your password)"
    sudo apt-get update -qq <"$tty" && sudo apt-get install -y -qq git ca-certificates curl <"$tty"
  fi
  if [ -d "$dest/.git" ]; then
    echo "==> Updating $dest"
    git -C "$dest" pull --ff-only -q || echo "warning: could not update $dest; using it as it is" >&2
  else
    echo "==> Cloning into $dest"
    mkdir -p "$(dirname "$dest")"
    git clone -q --branch "$branch" "$repo" "$dest"
  fi

  cd "$dest/ubuntu-fresh-install-files"
  ./bootstrap.sh <"$tty"

  if [ "${NO_AGENT:-0}" = 1 ] || [ "$tty" = /dev/null ]; then
    echo
    echo "Next: cd $PWD && claude \"\$(cat agent-prompt.txt)\""
    return 0
  fi
  echo
  echo "==> Starting Claude Code. Sign in when asked; Claude then runs the setup and tells you when it needs you."
  exec claude "$(cat agent-prompt.txt)" </dev/tty
}

main "$@"
