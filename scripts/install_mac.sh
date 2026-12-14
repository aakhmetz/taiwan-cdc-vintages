#!/bin/bash
# =============================================================================
#  install_mac.sh: install (or remove) the daily capture job on this Mac.
#
#    bash scripts/install_mac.sh            install / reinstall (daily at 10:07)
#    bash scripts/install_mac.sh uninstall  remove the job
#    launchctl kickstart -k gui/$(id -u)/local.taiwan-cdc-vintages   run now
#
#  The job is a launchd agent: it runs while you are logged in; if the Mac is
#  asleep at 10:07 it runs when the Mac wakes. It stops itself after the
#  END_DATE set in scripts/run_daily_mac.sh.
# =============================================================================
set -euo pipefail
LABEL="local.taiwan-cdc-vintages"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/taiwan-cdc-vintages.log"
DOMAIN="gui/$(id -u)"

launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
if [[ "${1:-}" == "uninstall" ]]; then
  rm -f "$PLIST"
  echo "Removed $LABEL."
  exit 0
fi

mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$REPO/scripts/run_daily_mac.sh</string>
  </array>
  <key>StartCalendarInterval</key>
  <dict>
    <key>Hour</key>
    <integer>10</integer>
    <key>Minute</key>
    <integer>7</integer>
  </dict>
  <key>StandardOutPath</key>
  <string>$LOG</string>
  <key>StandardErrorPath</key>
  <string>$LOG</string>
  <key>ProcessType</key>
  <string>Background</string>
  <key>LowPriorityIO</key>
  <true/>
</dict>
</plist>
EOF
plutil -lint "$PLIST" >/dev/null
launchctl bootstrap "$DOMAIN" "$PLIST"
echo "Installed $LABEL: daily at 10:07 local time; log $LOG"
