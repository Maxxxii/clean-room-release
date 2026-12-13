#!/usr/bin/env bash
# demo.sh: shows what clean-room.sh catches, on a throwaway copy of this repo. Also the repo's self-test.
# Needs Docker. Takes a few minutes. Exits 0 only if every scenario ends as expected.
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
(cd "$here" && tar --exclude=.git -cf - .) | tar -xf - -C "$work"
cd "$work" || exit 1
git init -q
commit() { git add -A && git -c user.name=demo -c user.email=demo@example.invalid commit -qm "$1"; }
commit "baseline"

results=()
run() {  # $1 = label, $2 = expected (PASS/FAIL), $3 = previous ref (optional)
  printf '\n\n######## %s (expected: %s) ########\n' "$1" "$2"
  local got=PASS
  "$here/clean-room.sh" "$work" ${3:+"$3"} || got=FAIL
  results+=("$([[ $got == "$2" ]] && echo "as expected" || echo "UNEXPECTED")  $1: $got")
}

# 1. Everything declared: green.
run "1. all dependencies declared" PASS

# 2. A dependency that only exists on the developer's machine: the service dies in the clean room.
grep -v '^python3-yaml$' example/packages.txt >p.tmp && mv p.tmp example/packages.txt
commit "forget to declare python3-yaml"
run "2. undeclared dependency (python3-yaml)" FAIL
git reset -q --hard HEAD~1

# 3. An installer that copies over the old version: a file removed in v2 survives the upgrade.
# shellcheck disable=SC2016  # $here must stay literal: it is expanded when install.sh runs
write_installer() {  # $@ = files to copy
  printf '#!/usr/bin/env bash\nset -euo pipefail\nhere="$(cd "$(dirname "$0")" && pwd)"\nmkdir -p /opt/example-app\n' >example/install.sh
  for f in "$@"; do printf 'cp "$here/%s" /opt/example-app/\n' "$f" >>example/install.sh; done
}
echo "# helper removed in v2" >example/legacy.py
write_installer server.py config.yaml legacy.py
commit "v1 ships legacy.py, installer copies without cleaning"
rm example/legacy.py
write_installer server.py config.yaml
commit "v2 drops legacy.py"
run "3. upgrade leaves a stale file (legacy.py)" FAIL HEAD~1

printf '\n\n######## Summary ########\n'
printf '%s\n' "${results[@]}"
[[ "${results[*]}" != *UNEXPECTED* ]]
