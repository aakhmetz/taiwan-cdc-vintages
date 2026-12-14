#!/bin/bash
# =============================================================================
#  run_daily_mac.sh: daily entry point on a Mac in Taiwan (launchd agent).
#
#  Taiwan CDC's file server accepts connections only from inside Taiwan, so the
#  capture cannot run on GitHub's servers. This wrapper:
#    1. stops and removes the daily job after END_DATE (and reminds you during
#       the last REMIND_DAYS days with a macOS notification);
#    2. pulls the repository, runs scripts/snapshot.sh with PUBLISH=1;
#    3. shows a macOS notification if the capture fails.
#  Installed by scripts/install_mac.sh; log: ~/Library/Logs/taiwan-cdc-vintages.log
#  To extend the archive period: change END_DATE below and commit.
# =============================================================================
END_DATE="2027-07-31"      # last day the job runs (local time)
REMIND_DAYS=14
LABEL="local.taiwan-cdc-vintages"

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

notify() {
  /usr/bin/osascript -e "display notification \"$1\" with title \"Taiwan CDC archive\"" >/dev/null 2>&1 || true
}

today="$(date +%Y-%m-%d)"
echo "=== $(date '+%Y-%m-%d %H:%M:%S %Z') ==="

if [[ "$today" > "$END_DATE" ]]; then
  echo "End date $END_DATE has passed: removing the daily job ($PLIST)."
  notify "The archive period ended on $END_DATE. The daily capture job has been removed; run scripts/install_mac.sh to restart it."
  rm -f "$PLIST"
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null   # ends this process too
  exit 0
fi

days_left=$(( ( $(date -j -f %Y-%m-%d "$END_DATE" +%s) - $(date -j -f %Y-%m-%d "$today" +%s) ) / 86400 ))
if (( days_left <= REMIND_DAYS )); then
  notify "Daily capture stops after $END_DATE ($days_left days left). To extend, change END_DATE in scripts/run_daily_mac.sh."
fi

cd "$REPO" || { notify "Repository not found: $REPO"; exit 1; }
git pull -q --rebase || echo "git pull failed; continuing with the local copy"
PUBLISH=1 bash scripts/snapshot.sh
rc=$?
if (( rc != 0 )); then
  notify "Capture failed (exit $rc). See ~/Library/Logs/taiwan-cdc-vintages.log"
fi
exit $rc
