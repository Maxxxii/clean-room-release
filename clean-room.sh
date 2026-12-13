#!/usr/bin/env bash
# clean-room.sh: install and smoke-test a project in a fresh container, using only what is in git.
# Same command locally and in CI. Needs Docker.
#
# Usage: ./clean-room.sh [project-dir] [previous-git-ref]
#   project-dir       repo with a release-guard.conf (default: current directory)
#   previous-git-ref  e.g. HEAD~1 or v1.2.0: also checks that upgrading from it leaves no stale files
set -euo pipefail

project="$(cd "${1:-.}" && pwd)"
prev_ref="${2:-}"
guard="$(cd "$(dirname "$0")" && pwd)/scripts"

[[ -f "$project/release-guard.conf" ]] \
  || { echo "No release-guard.conf in $project (copy the example from this repo and edit it)." >&2; exit 2; }
image=$(bash -c 'source "$1/release-guard.conf"; echo "${IMAGE:-ubuntu:24.04}"' _ "$project")

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/src"

if git -C "$project" rev-parse -q --verify HEAD >/dev/null 2>&1; then
  # Committed and modified tracked files only. Something that exists only on your machine does not exist here.
  snapshot=$(git -C "$project" stash create || true)
  git -C "$project" archive "${snapshot:-HEAD}" | tar -xf - -C "$tmp/src"
  untracked=$(git -C "$project" ls-files --others --exclude-standard)
  [[ -z "$untracked" ]] || echo "note: untracked files are NOT used (git add them if needed): $(head -n 5 <<<"$untracked" | xargs)"
else
  echo "warning: $project has no git commits yet, so all files are used" >&2
  (cd "$project" && tar --exclude=.git -cf - .) | tar -xf - -C "$tmp/src"
fi

args=(-v "$tmp/src:/src:ro" -v "$guard:/guard:ro")
if [[ -n "$prev_ref" ]]; then
  if git -C "$project" rev-parse -q --verify "$prev_ref^{commit}" >/dev/null 2>&1; then
    mkdir "$tmp/prev"
    git -C "$project" archive "$prev_ref" | tar -xf - -C "$tmp/prev"
    args+=(-v "$tmp/prev:/prev:ro")
  else
    echo "note: $prev_ref not found, skipping the upgrade check"
  fi
fi

docker run --rm -e GITHUB_ACTIONS "${args[@]}" "$image" bash /guard/smoke.sh
