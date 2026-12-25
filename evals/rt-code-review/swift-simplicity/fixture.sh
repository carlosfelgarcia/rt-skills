#!/usr/bin/env bash
# Builds the case's reviewed repo at <dir>: a commit of base/, then a commit
# of head/ on top of it. Prints the base SHA. The SHAs are the same on every
# run, because the author, committer and dates are fixed.
set -euo pipefail

if [ $# -ne 1 ]; then
  echo "usage: $0 <dir>" >&2
  exit 2
fi

case_dir="$(cd "$(dirname "$0")" && pwd)"
dir="$1"

if [ -e "$dir" ] && [ -n "$(ls -A "$dir")" ]; then
  echo "error: $dir exists and is not empty" >&2
  exit 1
fi
mkdir -p "$dir"

export GIT_AUTHOR_NAME="Trailhead Dev"
export GIT_AUTHOR_EMAIL="dev@trailhead.example"
export GIT_COMMITTER_NAME="Trailhead Dev"
export GIT_COMMITTER_EMAIL="dev@trailhead.example"
export GIT_CONFIG_NOSYSTEM=1
export GIT_CONFIG_GLOBAL=/dev/null

git_() {
  git -C "$dir" -c commit.gpgsign=false -c core.autocrlf=false -c core.hooksPath=/dev/null "$@"
}

git_ init -q -b main

cp -R "$case_dir/base/." "$dir/"
git_ add -A
GIT_AUTHOR_DATE="2026-01-05T10:00:00Z" GIT_COMMITTER_DATE="2026-01-05T10:00:00Z" \
  git_ commit -q -m "Add track points and the CSV line reader"
base_sha="$(git_ rev-parse HEAD)"

git_ rm -q -r .
cp -R "$case_dir/head/." "$dir/"
git_ add -A
GIT_AUTHOR_DATE="2026-01-09T16:30:00Z" GIT_COMMITTER_DATE="2026-01-09T16:30:00Z" \
  git_ commit -q -m "Add the hike log: storage, totals, CSV import and the entry form"

echo "$base_sha"
