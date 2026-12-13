#!/usr/bin/env bash
# smoke.sh: runs INSIDE a fresh container (started by clean-room.sh). No AI, no network calls except apt.
#   /src  = current version (tracked files only), /prev = previous version (optional)
# Checks: declared packages are enough, install works, the service answers,
# an upgrade from /prev leaves no stale files, and uninstall leaves nothing behind.
set -uo pipefail
export DEBIAN_FRONTEND=noninteractive

fail() { [[ -n "${GITHUB_ACTIONS:-}" ]] && echo "::error::$*" || echo "FAIL: $*"; exit 1; }
warn() { [[ -n "${GITHUB_ACTIONS:-}" ]] && echo "::warning::$*" || echo "WARNING: $*"; }
step() { printf '\n==> %s\n' "$*"; }
ok()   { echo "ok: $*"; }

mkdir -p /work && cp -a /src /work/current
cd /work/current || exit 1
[[ -f release-guard.conf ]] || fail "release-guard.conf not found in the repo root"
# shellcheck source=/dev/null
source ./release-guard.conf
for v in PACKAGES_FILE INSTALL UNINSTALL INSTALL_DIR START HEALTH_PORT; do
  [[ -n "${!v:-}" ]] || fail "release-guard.conf: $v is not set"
done
TIMEOUT=${TIMEOUT:-20}
HEALTH_PATH=${HEALTH_PATH:-}

install_packages() {  # $1 = packages file; installs exactly what it lists
  local pkgs
  pkgs=$(sed 's/#.*//' "$1" | xargs)
  [[ -z "$pkgs" ]] && return 0
  # shellcheck disable=SC2086
  apt-get install -y --no-install-recommends $pkgs >/tmp/apt.log 2>&1 \
    || { tail -n 20 /tmp/apt.log; fail "could not install declared packages: $pkgs"; }
  ok "installed declared packages: $pkgs"
}

snapshot() {  # sorted list of everything under INSTALL_DIR
  [[ -d "$INSTALL_DIR" ]] && (cd "$INSTALL_DIR" && find . -mindepth 1 | sort)
}

healthy() (  # subshell: a failed /dev/tcp connect must not kill the script
  exec 3<>"/dev/tcp/127.0.0.1/$HEALTH_PORT" || exit 1
  [[ -z "$HEALTH_PATH" ]] && exit 0
  printf 'GET %s HTTP/1.0\r\nHost: localhost\r\n\r\n' "$HEALTH_PATH" >&3
  IFS= read -r -t 5 status <&3 || exit 1
  [[ "$status" == HTTP/*" 200"* ]]
) 2>/dev/null

alive() {  # a zombie still answers kill -0, so read the real state from /proc
  [[ -r "/proc/$1/stat" ]] && [[ "$(sed 's/.*) //' "/proc/$1/stat" | cut -d' ' -f1)" != Z ]]
}

show_log() { echo "--- service output (last 30 lines) ---"; tail -n 30 /tmp/service.log; echo "---"; }

run_and_check() {  # $1 = label
  healthy && fail "$1: something already answers on port $HEALTH_PORT before start"
  setsid bash -c "$START" >/tmp/service.log 2>&1 &
  local pid=$! waited=0
  until healthy; do
    if ! alive "$pid"; then
      show_log; fail "$1: service exited before answering (often a dependency missing from $PACKAGES_FILE)"
    fi
    if (( waited++ >= TIMEOUT )); then
      kill -- -"$pid" 2>/dev/null; show_log
      fail "$1: nothing answered on port $HEALTH_PORT${HEALTH_PATH:+ (GET $HEALTH_PATH = 200)} within ${TIMEOUT}s"
    fi
    sleep 1
  done
  ok "$1: answering on port $HEALTH_PORT${HEALTH_PATH:+ (GET $HEALTH_PATH = 200)} after ${waited}s"
  kill -- -"$pid" 2>/dev/null; wait "$pid" 2>/dev/null
  for _ in 1 2 3 4 5; do healthy || return 0; sleep 1; done
  fail "$1: service still answering after it was stopped"
}

uninstall_and_check() {  # $1 = label
  bash -c "$UNINSTALL" || fail "$1: uninstall command failed"
  if [[ -d "$INSTALL_DIR" && -n "$(ls -A "$INSTALL_DIR")" ]]; then
    fail "$1: uninstall left files behind in $INSTALL_DIR: $(snapshot | head -n 10 | xargs)"
  fi
  ok "$1: uninstall left nothing behind"
}

step "Clean room: $(. /etc/os-release && echo "$PRETTY_NAME"), only declared packages from $PACKAGES_FILE"
apt-get update >/tmp/apt.log 2>&1 || { tail -n 20 /tmp/apt.log; fail "apt-get update failed"; }
install_packages "$PACKAGES_FILE"

step "Fresh install"
bash -c "$INSTALL" || fail "fresh install: install command failed"
fresh=$(snapshot)
[[ -n "$fresh" ]] || fail "fresh install: nothing was installed into $INSTALL_DIR"
ok "fresh install: $(wc -l <<<"$fresh") files in $INSTALL_DIR"
run_and_check "fresh install"
uninstall_and_check "fresh install"

upgrade_checked=""
if [[ -d /prev ]]; then
  step "Upgrade from the previous version"
  cp -a /prev /work/prev
  # The previous version installs with its own config if it has one.
  if (cd /work/prev && { [[ ! -f release-guard.conf ]] || source ./release-guard.conf; } \
        && install_packages "$PACKAGES_FILE" && bash -c "$INSTALL") >/tmp/prev.log 2>&1; then
    ok "previous version installed"
    # shellcheck disable=SC2031  # the subshell above used the previous version's INSTALL on purpose
    bash -c "$INSTALL" || fail "upgrade: install command failed on top of the previous version"
    stale=$(comm -13 <(echo "$fresh") <(snapshot))
    [[ -z "$stale" ]] || fail "upgrade left stale files (not in a fresh install): $(head -n 10 <<<"$stale" | xargs)"
    ok "upgrade: same files as a fresh install"
    upgrade_checked=", upgrade"
    run_and_check "upgraded install"
    uninstall_and_check "upgraded install"
  else
    tail -n 10 /tmp/prev.log
    warn "previous version could not be installed, so the upgrade check was skipped"
  fi
fi

printf '\nPASS: everything needed is declared in the repo, and install, start%s and uninstall are clean.\n' \
  "$upgrade_checked"
