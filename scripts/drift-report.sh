#!/usr/bin/env bash
# drift-report.sh: lists changes made by hand on a Debian/Ubuntu/Mint machine, i.e. things a build
# from the repo would NOT reproduce. Read-only: it changes nothing (except the file --save-baseline writes).
#
# Usage: drift-report.sh [--days N] [--baseline FILE] [--save-baseline FILE]
#   --save-baseline FILE  run once on a clean machine/image: saves its manually installed packages
#   --baseline FILE       on a test machine: show packages installed on top of that baseline
#   --days N              how far back to look in apt history and /etc (default 30)
set -uo pipefail

days=30 baseline="" save=""
while (( $# )); do
  case "$1" in
    --days) days=$2; shift 2 ;;
    --baseline) baseline=$2; shift 2 ;;
    --save-baseline) save=$2; shift 2 ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

if [[ -n "$save" ]]; then
  apt-mark showmanual | sort >"$save"
  echo "saved $(wc -l <"$save") manually installed packages to $save"
  exit 0
fi

section() { printf '\n## %s\n' "$1"; }
since=$(date -d "-$days days" +%F)

echo "# Drift report: $(hostname), $(date -u +%F)"

section "Packages installed on top of the baseline"
if [[ -n "$baseline" ]]; then
  comm -13 "$baseline" <(apt-mark showmanual | sort)
else
  echo "(no --baseline given: run with --save-baseline on a clean image first)"
fi

section "apt commands run since $since"
# history.log is rotated into .gz files; zcat -f reads both.
zcat -f /var/log/apt/history.log* 2>/dev/null \
  | awk -v since="$since" '/^Start-Date:/ {d=$2} /^Commandline:/ && d>=since {sub(/^Commandline: /, ""); print d, $0}' \
  | sort -r  # newest first

section "Python packages installed outside apt (/usr/local)"
find /usr/local/lib/python3*/dist-packages -mindepth 1 -maxdepth 1 \
  ! -name '__pycache__' ! -name '*.dist-info' 2>/dev/null | sort

section "Files in /usr/local/bin and /opt (never installed by apt)"
find /usr/local/bin /opt -mindepth 1 -maxdepth 1 -printf '%TY-%Tm-%Td  %p\n' 2>/dev/null | sort

section "systemd units in /etc/systemd/system not owned by any package"
for unit in /etc/systemd/system/*.service /etc/systemd/system/*.timer; do
  [[ -f "$unit" && ! -L "$unit" ]] || continue
  dpkg -S "$unit" >/dev/null 2>&1 || echo "$unit"
done

section "Files under /etc changed in the last $days days"
find /etc -type f -mtime -"$days" 2>/dev/null | sort

printf '\nAnything listed above that your service needs should be added to the repo (packages list, install script, config).\n'
