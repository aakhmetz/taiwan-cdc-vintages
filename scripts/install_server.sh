#!/bin/bash
# =============================================================================
#  install_server.sh: add (or remove) the capture job on a Linux server in
#  Taiwan. Run it in the server's copy of the repository:
#    bash scripts/install_server.sh             add or update the cron entry
#    bash scripts/install_server.sh uninstall   remove the cron entry
#  The job runs at 07:07 and 19:07 server time (Taiwan): Taiwan CDC regenerates
#  its files at about 06:15-06:45, and the evening run is a second chance if it
#  is late. The job removes itself after END_DATE (scripts/run_daily_server.sh).
#  Needs: git, curl, gzip, flock, crontab, the GitHub CLI (gh) on PATH or in
#  ~/.local/bin, and a GitHub token in ~/.config/taiwan-cdc-vintages/github_token
#  (mode 600): fine-grained, this repository only, "Contents: Read and write".
# =============================================================================
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
MARK="# taiwan-cdc-vintages"
SCHEDULE="7 7,19 * * *"
export PATH="$HOME/.local/bin:$HOME/bin:$PATH"

others="$(crontab -l 2>/dev/null | grep -v -F "$MARK" || true)"

if [[ "${1:-}" == "uninstall" ]]; then
  if [[ -n "$others" ]]; then printf '%s\n' "$others" | crontab -; else crontab -r 2>/dev/null || true; fi
  echo "Removed the cron entry."
  exit 0
fi

for c in git curl gzip flock crontab gh; do
  command -v "$c" >/dev/null || { echo "Missing: $c" >&2; exit 1; }
done
[[ -s "$HOME/.config/taiwan-cdc-vintages/github_token" ]] \
  || echo "Warning: no token in ~/.config/taiwan-cdc-vintages/github_token" >&2

# Repository-local git settings for unattended runs. The empty entry clears any
# helper set globally, so the token is neither taken from nor saved to another
# store; git reads it from $GH_TOKEN, exported by run_daily_server.sh.
cd "$REPO"
git config --unset-all credential.helper || true
git config --add credential.helper ''
git config --add credential.helper '!f() { test "$1" = get || return 0; echo username=x-access-token; echo "password=$GH_TOKEN"; }; f'
git config push.default simple
mkdir -p log

line="$SCHEDULE /bin/bash \"$REPO/scripts/run_daily_server.sh\" >> \"$REPO/log/capture.log\" 2>&1 $MARK"
{ if [[ -n "$others" ]]; then printf '%s\n' "$others"; fi; printf '%s\n' "$line"; } | crontab -
echo "Installed: $line"
echo "Server time zone: $(date +%Z); the schedule is in server time."
