#!/usr/bin/env bash
# One command for a fresh CachyOS machine: bootstrap, install, login, verify, teardown.
# The passwordless sudo grant is always removed on exit, even if a step fails.
#
# Usage: run-all.sh [--no-claude] [--skip-login]
set -uo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

claude_flag=""
skip_login=0
for a in "$@"; do
  case "$a" in
    --no-claude)  claude_flag="--no-claude" ;;
    --skip-login) skip_login=1 ;;
    *) echo "unknown option: $a" >&2; exit 2 ;;
  esac
done

trap '"$HERE/teardown.sh"' EXIT
"$HERE/bootstrap.sh" $claude_flag || exit 1

"$HERE/install.sh"
install_rc=$?

if [ "$skip_login" -eq 0 ]; then
  "$HERE/login.sh"
fi

"$HERE/verify.sh"
verify_rc=$?

[ "$install_rc" -eq 0 ] && [ "$verify_rc" -eq 0 ]
