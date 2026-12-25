#!/bin/bash
# =============================================================================
#  run_daily_server.sh: entry point on an always-on Linux server in Taiwan
#  (cron; installed by scripts/install_server.sh).
#
#  Taiwan CDC's file server accepts connections only from inside Taiwan, so the
#  capture cannot run on GitHub's servers. This wrapper:
#    1. removes its own cron entry after END_DATE;
#    2. skips the run if the previous one is still running;
#    3. pulls the repository and runs scripts/snapshot.sh with PUBLISH=1,
#       authenticating to GitHub with the token in TOKEN_FILE (a fine-grained
#       token with write access to this repository only).
#  Log: log/capture.log in the repository folder (not tracked by git).
#  Missed captures are reported by the weekly watchdog
#  (.github/workflows/watchdog.yml), which makes GitHub e-mail the owner.
#  To extend the archive period: change END_DATE below and commit.
# =============================================================================
END_DATE="2027-07-31"          # last day the job runs (server local time)
MARK="# taiwan-cdc-vintages"   # marks this job's line in the crontab
TOKEN_FILE="${TOKEN_FILE:-$HOME/.config/taiwan-cdc-vintages/github_token}"

export PATH="$HOME/.local/bin:$HOME/bin:/usr/local/bin:/usr/bin:/bin"
REPO="$(cd "$(dirname "$0")/.." && pwd)"

echo "=== $(date '+%Y-%m-%d %H:%M:%S %Z') ==="
today="$(date +%Y-%m-%d)"
if [[ "$today" > "$END_DATE" ]]; then
  echo "End date $END_DATE has passed: removing the cron entry."
  crontab -l 2>/dev/null | grep -v -F "$MARK" | crontab -
  exit 0
fi

mkdir -p "$HOME/.cache"
exec 9>"$HOME/.cache/taiwan-cdc-vintages.lock"
if ! flock -n 9; then echo "Previous run still in progress; skipping."; exit 0; fi

if [[ ! -s "$TOKEN_FILE" ]]; then echo "GitHub token not found: $TOKEN_FILE" >&2; exit 4; fi
GH_TOKEN="$(tr -d '[:space:]' < "$TOKEN_FILE")"
export GH_TOKEN   # used by gh, and by git through the credential helper set by install_server.sh

cd "$REPO" || exit 1
git pull -q --rebase || { git rebase --abort 2>/dev/null; echo "git pull failed; continuing with the local copy"; }
PUBLISH=1 bash scripts/snapshot.sh
exit $?
