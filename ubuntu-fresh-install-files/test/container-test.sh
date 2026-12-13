#!/usr/bin/env bash
# Test loop: run bootstrap, install.sh twice (fresh, then re-run for idempotency)
# and verify.sh in a throwaway Ubuntu container. No systemd and no desktop in a
# container, so WARP registration, the tunnel test and GNOME settings are skipped
# (verify.sh reports them as "skip").
#
# Usage: test/container-test.sh [image] [install.sh options...]
#   image defaults to docker.io/library/ubuntu:26.04 (the release in use; 24.04 is still supported but not tested). Needs podman (or docker as ENGINE=docker).
#   KEEP=1 keeps the container afterwards for inspection (podman exec -it <name> bash).
set -uo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
KB=$(cd "$HERE/../.." && pwd)
ENGINE=${ENGINE:-podman}
IMAGE=${1:-docker.io/library/ubuntu:26.04}
shift || true
NAME=ufi-$(echo "$IMAGE" | sed 's/.*://; s/[^a-z0-9]//g')-$$
OUT=${OUT:-$KB/.test-logs}/$NAME
mkdir -p "$OUT"

$ENGINE run -d --name "$NAME" -v "$KB:/kb:ro,Z" "$IMAGE" sleep infinity >/dev/null || exit 1
[ "${KEEP:-0}" = 1 ] || trap '$ENGINE rm -f "$NAME" >/dev/null' EXIT

as_root() { $ENGINE exec "$NAME" bash -c "$1"; }
as_user() { $ENGINE exec -u tester -w /home/tester "$NAME" bash -lc "$1"; }

as_root 'apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq sudo >/dev/null &&
         useradd -m -s /bin/bash tester && echo "tester ALL=(ALL) NOPASSWD: ALL" >/etc/sudoers.d/tester' || exit 1

rc=0
as_user '/kb/ubuntu-fresh-install-files/bootstrap.sh --no-claude' >"$OUT/0-bootstrap.log" 2>&1 || rc=1
as_user 'cp ~/.bashrc /tmp/bashrc.before'
for run in 1 2; do
  start=$(date +%s)
  as_user "/kb/ubuntu-fresh-install-files/install.sh $*" >"$OUT/$run-install.log" 2>&1
  r=$?
  echo "install run $run: rc=$r in $(( $(date +%s) - start ))s" | tee -a "$OUT/summary.txt"
  [ $r -eq 0 ] || rc=1
  as_user 'diff /tmp/bashrc.before ~/.bashrc' >"$OUT/$run-bashrc.diff" 2>&1
done
# What the user runs later: the apt hooks refresh the extras repo and the user toolchains.
as_user 'sudo /usr/local/sbin/ubuntu-extras-update repo --force && sudo apt-get update && sudo apt-get -s upgrade | grep -c "^Inst " || true' \
  >"$OUT/2b-apt-update.log" 2>&1 || rc=1
echo "apt update hook: $(grep -c '^ubuntu-extras' "$OUT/2b-apt-update.log") extras lines, upgradable: $(tail -1 "$OUT/2b-apt-update.log")" | tee -a "$OUT/summary.txt"
# Superwhisper needs a systemd user session (none here): check its installer resolves and verifies.
as_user 'curl -fsSL https://tux.superwhisper.com/install.sh | sh -s -- --dry-run' >"$OUT/2c-superwhisper-dry-run.log" 2>&1
echo "superwhisper dry-run: rc=$?" | tee -a "$OUT/summary.txt"
as_user '/kb/ubuntu-fresh-install-files/verify.sh' >"$OUT/3-verify.log" 2>&1 || rc=1
as_user '/kb/ubuntu-fresh-install-files/teardown.sh' >"$OUT/4-teardown.log" 2>&1
$ENGINE cp "$NAME:/home/tester/.cache/ubuntu-fresh-install/logs" "$OUT/job-logs" 2>/dev/null
tail -1 "$OUT/3-verify.log" | tee -a "$OUT/summary.txt"
echo "logs: $OUT"
exit $rc
