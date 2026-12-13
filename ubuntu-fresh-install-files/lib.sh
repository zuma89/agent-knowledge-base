#!/usr/bin/env bash
# Shared helpers for the Ubuntu fresh-install scripts. Source this file; do not run it.

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
USER=${USER:-$(id -un)}   # unset under sudo -i, cron, podman exec
export USER
KB=$(dirname "$HERE")
export KB HERE

# shellcheck source=/dev/null
. /etc/os-release
CODENAME=${UBUNTU_CODENAME:-${VERSION_CODENAME:-noble}}
ARCH=$(dpkg --print-architecture)
export CODENAME ARCH

mkdir -p "$HOME/.local/bin"
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac
export PATH="$PATH:$HOME/.cargo/bin:$HOME/.opencode/bin:$HOME/.grok/bin:$HOME/go/bin"

CACHE=${XDG_CACHE_HOME:-$HOME/.cache}/ubuntu-fresh-install
LOGDIR=$CACHE/logs
DEBDIR=$CACHE/debs
mkdir -p "$LOGDIR" "$DEBDIR"
export CACHE LOGDIR DEBDIR

SUDOERS_FILE=/etc/sudoers.d/90-claude-bootstrap
KEYRINGS=/etc/apt/keyrings
SOURCES=/etc/apt/sources.list.d

FAILED=()
NEEDS=()
JOBS=()

log()   { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn()  { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }
needs() { NEEDS+=("$*"); warn "needs you: $*"; }
have()  { command -v "$1" >/dev/null 2>&1; }
# qgrep: `grep -q` for pipelines. grep -q exits on the first match, the writer gets
# SIGPIPE, and under `set -o pipefail` the whole pipeline then reports failure.
qgrep() { grep "$@" >/dev/null; }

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

# bg <name> <command...>: run in the background, output to $LOGDIR/<name>.log.
# Collect with wait_all. Use only for work that does not take the apt/dpkg lock.
bg() {
  local name=$1
  shift
  ("$@") >"$LOGDIR/$name.log" 2>&1 &
  JOBS+=("$name:$!")
  log "started in background: $name"
}

wait_all() {
  local j name pid
  for j in "${JOBS[@]}"; do
    name=${j%%:*}
    pid=${j##*:}
    if wait "$pid"; then
      log "done: $name"
    else
      FAILED+=("$name")
      warn "failed: $name (last lines of $LOGDIR/$name.log):"
      tail -n 8 "$LOGDIR/$name.log" | sed 's/^/     /' >&2
    fi
  done
  JOBS=()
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

# True on a real boot with systemd as PID 1 (false in containers and chroots).
has_systemd() { [ -d /run/systemd/system ]; }

# True when a desktop session bus is reachable (gsettings works).
# gs: gsettings for the user's dconf database, with or without a desktop session.
# Without one, a private D-Bus session starts dconf just for this call; the values
# are written to ~/.config/dconf/user and GNOME reads them at the next login.
gs() {
  if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then gsettings "$@"
  else dbus-run-session -- gsettings "$@" 2>/dev/null; fi
}
has_desktop() { [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && have gsettings && gsettings list-schemas >/dev/null 2>&1; }

in_container() { [ -f /run/.containerenv ] || [ -f /.dockerenv ] || { have systemd-detect-virt && systemd-detect-virt -cq; }; }

apt_get() {
  # UBUNTU_EXTRAS_NO_USER: the apt hook must not update user toolchains while install.sh installs them.
  sudo env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a UBUNTU_EXTRAS_NO_USER=1 \
    apt-get -y -q -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "$@"
}

# pkg_ok <name>: the package is fully installed.
pkg_ok() { [ "$(dpkg-query -W -f='${db:Status-Status}' "$1" 2>/dev/null)" = installed ]; }
pkg_ver() { dpkg-query -W -f='${Version}' "$1" 2>/dev/null; }

# apt_install <pkg>...: one apt transaction for every missing package. Packages
# with no install candidate are skipped with a warning instead of failing the batch.
apt_install() {
  local p pol want=() missing=()
  for p in "$@"; do
    pkg_ok "$p" && continue
    # Capture first: `apt-cache | grep -q` dies of SIGPIPE under pipefail.
    pol=$(apt-cache policy "$p" 2>/dev/null)
    if [[ $pol == *"Candidate: "[!\(]* ]]; then
      want+=("$p")
    else
      missing+=("$p")
    fi
  done
  [ "${#missing[@]}" -eq 0 ] || warn "no install candidate on $CODENAME: ${missing[*]}"
  [ "${#want[@]}" -eq 0 ] && return 0
  apt_get install --no-install-recommends "${want[@]}" || apt_get install "${want[@]}"
}

# add_repo <name> <key-url[,key-url...]> <uri> <suite> <components> [arch]
# Writes /etc/apt/keyrings/<name>.gpg (binary, every key concatenated) and a
# deb822 /etc/apt/sources.list.d/<name>.sources. Idempotent; returns 0 if nothing changed.
add_repo() {
  local name=$1 keys=$2 uri=$3 suite=$4 comps=$5 arch=${6:-$ARCH}
  local kr="$KEYRINGS/$name.gpg" src="$SOURCES/$name.sources" tmp url
  tmp=$(mktemp -d)
  local -a urls
  IFS=, read -ra urls <<<"$keys"
  for url in "${urls[@]}"; do
    curl -fsSL --retry 3 "$url" -o "$tmp/key" || { rm -rf "$tmp"; warn "key download failed: $url"; return 1; }
    if grep -q -- '-----BEGIN PGP' "$tmp/key"; then
      gpg --batch --yes --dearmor -o "$tmp/key.gpg" "$tmp/key" || { rm -rf "$tmp"; return 1; }
    else
      mv "$tmp/key" "$tmp/key.gpg"
    fi
    cat "$tmp/key.gpg" >>"$tmp/keyring.gpg"
    rm -f "$tmp/key" "$tmp/key.gpg"
  done
  sudo install -d -m 755 "$KEYRINGS"
  sudo install -m 644 "$tmp/keyring.gpg" "$kr"
  cat >"$tmp/src" <<EOF
Types: deb
URIs: $uri
Suites: $suite
Components: $comps
Architectures: $arch
Signed-By: $kr
EOF
  if ! cmp -s "$tmp/src" "$src"; then
    sudo install -m 644 "$tmp/src" "$src"
  fi
  rm -rf "$tmp"
}

# fetch <url> <dest>: download with retries to a temp name, then move into place.
fetch() {
  curl -fSL --retry 3 --retry-all-errors --retry-delay 2 --connect-timeout 20 -o "$2.part" "$1" && mv -f "$2.part" "$2"
}

# gh_latest_tag <owner/repo>: newest release tag, without the GitHub API (no rate limit).
gh_latest_tag() {
  curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$1/releases/latest" | sed 's#.*/tag/##'
}

# clone_or_pull <git-url> <dir>: shallow clone, or fast-forward an existing clone.
clone_or_pull() {
  if [ -d "$2/.git" ]; then git -C "$2" pull -q --ff-only; else git clone -q --depth 1 "$1" "$2"; fi
}

# install_bin <url> <name>: put a single static binary in /usr/local/bin.
install_bin() {
  local tmp
  tmp=$(mktemp)
  fetch "$1" "$tmp" || { rm -f "$tmp"; return 1; }
  sudo install -m 755 "$tmp" "/usr/local/bin/$2"
  rm -f "$tmp"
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
