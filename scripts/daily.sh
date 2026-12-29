#!/usr/bin/env bash
# Daily job: sync with main, log yesterday's weather, commit and push.
set -euo pipefail
cd "$(dirname "$0")/.."

# Sync with main first, then restart so the newest version of this script runs.
if [ -z "${DAILY_SYNCED:-}" ]; then
  git fetch origin main
  git checkout -B main FETCH_HEAD
  DAILY_SYNCED=1 exec bash scripts/daily.sh "$@"
fi

# Random rhythm: on a normal day there is a CHANCE percent chance of a commit,
# but never more than MAX_DAYS_WITHOUT days in a row without one. Skipped days
# are not lost: update.py backfills them on the next commit.
# Run with FORCE=1 to always commit.
CHANCE=50
MAX_DAYS_WITHOUT=5

today=$(TZ=Europe/Stockholm date +%F)
last=$(TZ=Europe/Stockholm git log -1 --grep='^Weather log:' --date=format-local:%F --format=%ad)
if [ -n "$last" ]; then
  days_since=$(( ($(date -u -d "$today" +%s) - $(date -u -d "$last" +%s)) / 86400 ))
else
  days_since=$((MAX_DAYS_WITHOUT + 1))
fi

if [ "${FORCE:-}" != 1 ] && [ "$days_since" -le "$MAX_DAYS_WITHOUT" ]; then
  roll=$((RANDOM % 100))
  if [ "$roll" -ge "$CHANCE" ]; then
    echo "Skipping today on purpose (random pause). Last log commit: $last, $days_since day(s) ago."
    exit 0
  fi
fi
echo "Committing today. Last log commit: ${last:-none}, $days_since day(s) ago."

python3 scripts/update.py

git add -A
if git diff --cached --quiet; then
  echo "No changes to commit."
  exit 0
fi

# Erik is the author (this is what counts on the GitHub contribution graph);
# the committer is whoever runs the script, so commits stay signed/verified.
git commit --author="Erik <104572224+Erik-Sandqvist@users.noreply.github.com>" \
  -m "Weather log: $(TZ=Europe/Stockholm date +%F)"

for delay in 0 2 4 8 16; do
  sleep "$delay"
  if git push origin HEAD:main; then
    echo "Pushed."
    exit 0
  fi
done
echo "Push failed." >&2
exit 1
