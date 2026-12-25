#!/usr/bin/env bash
# =============================================================================
#  snapshot.sh: capture new versions ("vintages") of Taiwan CDC open
#  surveillance files and record them with SHA-256 hashes.
#
#  Run twice daily by cron on a Linux server in Taiwan
#  (scripts/run_daily_server.sh); Taiwan CDC's server refuses connections from
#  outside Taiwan, so this cannot run on GitHub's servers.
#  For each file listed in files.txt:
#    * conditional download (If-Modified-Since = last recorded Last-Modified).
#      On Tuesdays (UTC), or with FORCE=1, every file is downloaded in full
#      and compared by hash, so a change the server did not date is caught;
#    * if its SHA-256 differs from the last stored version, the file is
#      gzipped (gzip -n: deterministic) and attached to a new GitHub release
#      tagged v<UTC timestamp>, and the manifests are updated.
#  Every run appends one line to manifests/checks.tsv.
#
#  Environment:
#    PUBLISH=1  create the release, commit and push the manifests.
#               Otherwise a dry run: everything is prepared in a temporary
#               directory and nothing in the repository is changed.
#    FORCE=1    download every file in full regardless of Last-Modified.
#  Exit status is non-zero if any download failed; successful files are
#  still stored.
# =============================================================================
set -uo pipefail

BASE="https://od.cdc.gov.tw/eic"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
STAMP="$(date -u +%Y-%m-%dT%H%M%SZ)"
TAG="v$STAMP"
WORK="$(mktemp -d)"
mkdir -p "$WORK/raw" "$WORK/headers" "$WORK/out"

PUBLISH="${PUBLISH:-0}"
if [[ "$PUBLISH" == "1" ]]; then
  MAN="$REPO/manifests"
else
  cp -R "$REPO/manifests" "$WORK/manifests"
  MAN="$WORK/manifests"
fi
LATEST="$MAN/latest.tsv"     # current version of each file
INDEX="$MAN/index.tsv"       # every stored version (append-only)
CHECKS="$MAN/checks.tsv"     # one line per run
RUNS="$MAN/runs"             # per-run details (only runs with news or errors)
mkdir -p "$RUNS"
RUN="$WORK/run.tsv"
HDR_VERSIONS="file\tsha256\tbytes\tlast_modified\tcaptured_utc\trelease_tag\tasset"

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'
  else shasum -a 256 "$1" | awk '{print $1}'; fi
}
# field n of the latest.tsv row for file f
latest_field() { awk -F'\t' -v f="$1" -v n="$2" 'NR>1 && $1==f {v=$n} END{print v}' "$LATEST" 2>/dev/null; }

FORCE="${FORCE:-0}"
[[ "$(date -u +%u)" == "2" ]] && FORCE=1   # Tuesday (UTC): full download

printf "file\turl\thttp_status\tbytes\tsha256\tlast_modified\tcaptured_utc\tstatus\trelease_tag\tasset\n" > "$RUN"
n_new=0; n_same=0; n_fail=0
while IFS= read -r line || [[ -n "$line" ]]; do
  f="${line%%#*}"; f="$(printf '%s' "$f" | tr -d '[:space:]')"
  [[ -z "$f" ]] && continue
  url="$BASE/$f"
  t="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  prev_sha="$(latest_field "$f" 2)"
  prev_lm="$(latest_field "$f" 4)"
  zopt=()
  [[ "$FORCE" != "1" && -n "$prev_sha" && -n "$prev_lm" ]] && zopt=(-z "$prev_lm")
  code="$(curl -sS -L --connect-timeout 30 --max-time 600 --retry 2 --retry-delay 20 ${zopt[@]+"${zopt[@]}"} \
            -D "$WORK/headers/$f.txt" -o "$WORK/raw/$f" -w '%{http_code}' "$url" \
            2>"$WORK/headers/$f.err")" || code="000"
  lm="$(grep -i '^last-modified:' "$WORK/headers/$f.txt" 2>/dev/null | tail -1 | cut -d' ' -f2- | tr -d '\r')"

  if [[ "$code" == "304" ]]; then
    n_same=$((n_same+1))
    printf "%s\t%s\t%s\t\t%s\t%s\t%s\t%s\t\t\n" "$f" "$url" "$code" "$prev_sha" "${lm:-$prev_lm}" "$t" "unchanged-304" >> "$RUN"
  elif [[ "$code" == "200" && -s "$WORK/raw/$f" ]]; then
    bytes="$(wc -c < "$WORK/raw/$f" | tr -d ' ')"
    sha="$(sha256 "$WORK/raw/$f")"
    if [[ "$sha" == "$prev_sha" ]]; then
      n_same=$((n_same+1))
      printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t\t\n" "$f" "$url" "$code" "$bytes" "$sha" "$lm" "$t" "unchanged-hash" >> "$RUN"
    else
      n_new=$((n_new+1))
      gzip -n -9 -c "$WORK/raw/$f" > "$WORK/out/$f.gz"
      printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n" "$f" "$url" "$code" "$bytes" "$sha" "$lm" "$t" "new" "$TAG" "$f.gz" >> "$RUN"
    fi
  else
    n_fail=$((n_fail+1))
    printf "%s\t%s\t%s\t\t\t%s\t%s\t%s\t\t\n" "$f" "$url" "$code" "$lm" "$t" "error" >> "$RUN"
    echo "FAILED: $f (HTTP $code) $(cat "$WORK/headers/$f.err" 2>/dev/null)" >&2
  fi
  rm -f "$WORK/raw/$f"   # keep disk use low; changed files are already gzipped
done < "$REPO/files.txt"

echo "Run $STAMP: new=$n_new unchanged=$n_same failed=$n_fail"

# ---- manifests ---------------------------------------------------------------
[[ -f "$CHECKS" ]] || printf "run_utc\tnew\tunchanged\tfailed\trelease_tag\n" > "$CHECKS"
if (( n_new > 0 || n_fail > 0 )); then cp "$RUN" "$RUNS/$STAMP.tsv"; fi
if (( n_new > 0 )); then
  [[ -f "$INDEX" ]] || printf "$HDR_VERSIONS\n" > "$INDEX"
  awk -F'\t' -v OFS='\t' 'NR>1 && $8=="new" {print $1,$5,$4,$6,$7,$9,$10}' "$RUN" > "$WORK/newrows.tsv"
  cat "$WORK/newrows.tsv" >> "$INDEX"
  { printf "$HDR_VERSIONS\n"
    { awk -F'\t' 'FNR==NR {n[$1]=1; next} FNR>1 && !($1 in n)' "$WORK/newrows.tsv" "$LATEST" 2>/dev/null
      cat "$WORK/newrows.tsv"; } | LC_ALL=C sort -t "$(printf '\t')" -k1,1
  } > "$WORK/latest.tsv"
  mv "$WORK/latest.tsv" "$LATEST"
fi
printf "%s\t%s\t%s\t%s\t%s\n" "$STAMP" "$n_new" "$n_same" "$n_fail" "$( (( n_new > 0 )) && echo "$TAG")" >> "$CHECKS"

# ---- publish -------------------------------------------------------------------
if [[ "$PUBLISH" == "1" ]]; then
  cd "$REPO" || exit 3   # gh and git act on the repository in the current folder
  if (( n_new > 0 )); then
    ( cd "$WORK/out" && for g in *.gz; do printf "%s  %s\n" "$(sha256 "$g")" "$g"; done > SHA256SUMS_gz.txt )
    cp "$RUNS/$STAMP.tsv" "$WORK/out/MANIFEST_$STAMP.tsv"
    gh release create "$TAG" "$WORK"/out/* \
      --title "Snapshot $STAMP" \
      --notes "Files whose content changed since the previously stored version (n = $n_new), downloaded $STAMP (UTC) from $BASE/. SHA-256 of the uncompressed files: MANIFEST_$STAMP.tsv (column sha256). SHA-256 of the .gz assets: SHA256SUMS_gz.txt. Source: Taiwan CDC open data (CC0; RODS_AcuteDiarrhea, Weekly_Age_County_Gender_19SC and _MPXV: CC BY 4.0, attribution Taiwan CDC)." \
      || { echo "release creation failed" >&2; exit 2; }
  fi
  git add manifests
  git commit -q -m "Snapshot $STAMP: $n_new new, $n_same unchanged, $n_fail failed" || true
  git pull -q --rebase || git rebase --abort 2>/dev/null
  git push -q || { echo "push failed" >&2; exit 3; }
else
  echo "Dry run: nothing published. Outputs in $WORK"
  echo "  run manifest: $RUN"
  ls -l "$WORK/out"
fi

(( n_fail > 0 )) && exit 1
exit 0
