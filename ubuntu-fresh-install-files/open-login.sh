#!/usr/bin/env bash
# For an agent: open login.sh in a new terminal window for the user, because the logins need
# a browser and typed input. Returns at once. When login.sh ends, its exit code is written to
# $CACHE/login.done (~/.cache/ubuntu-fresh-install/login.done); wait for that file.
#
# Usage: open-login.sh [login.sh options, e.g. --only gcloud,kube]
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_user

marker=$CACHE/login.done
runner=$CACHE/login-window.sh
rm -f "$marker"

if [ -z "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]; then
  echo "No desktop session here. Ask the user to run in a terminal: cd $HERE && ./login.sh $*" >&2
  exit 2
fi

{
  echo '#!/usr/bin/env bash'
  printf 'cd %q || exit 1\n' "$HERE"
  printf './login.sh'; printf ' %q' "$@"; echo
  printf 'echo $? >%q\n' "$marker"
  echo 'echo; read -r -p "Logins finished. Claude has been told. Press Enter to close this window. " _'
} >"$runner"
chmod +x "$runner"

if have ptyxis; then setsid ptyxis --new-window -x "bash $runner" >/dev/null 2>&1 &
elif have gnome-terminal; then setsid gnome-terminal -- bash "$runner" >/dev/null 2>&1 &
elif have x-terminal-emulator; then setsid x-terminal-emulator -e bash "$runner" >/dev/null 2>&1 &
else echo "No terminal emulator found. Ask the user to run: cd $HERE && ./login.sh $*" >&2; exit 2; fi

have notify-send && notify-send -a "Ubuntu setup" -i dialog-password "Claude needs you" \
  "A terminal window opened for the logins (gcloud, WARP, GitHub, 1Password, AI CLIs)." 2>/dev/null
echo "Opened login.sh in a new terminal window. Wait for $marker (it holds login.sh's exit code)."
