# Taiwan CDC open surveillance data: vintage archive

This repository keeps every published version ("vintage") of 21 open-data files from the
Taiwan Centers for Disease Control (Taiwan CDC), with SHA-256 hashes and capture times.

Taiwan CDC overwrites these files whenever it updates them. The NHI and RODS syndromic
series are updated weekly and the dengue line list daily, so earlier versions are lost.
Those earlier versions are the data that were actually available on a given date, and
real-time forecasts can only be evaluated fairly against them: a forecast made on date
*D* should be scored with what was known on *D*, including later revisions only as revisions.

## What is archived

| File | Content | Update | Licence |
|---|---|---|---|
| `NHI_Influenza_like_illness.csv` and 10 other `NHI_*.csv` | National Health Insurance visits by syndrome; year-week × county × age group × outpatient/inpatient, with total visits as denominator (from 2016) | weekly | CC0 |
| `RODS_Influenza_like_illness.csv` and 6 other `RODS_*.csv` | Emergency-department syndromic counts (RODS); year-week × county × age group, no denominator (from 2007) | weekly | CC0, except `RODS_AcuteDiarrhea.csv`: CC BY 4.0 |
| `Weekly_Age_County_Gender_19SC.csv` | COVID-19 with severe complications, weekly | weekly | CC BY 4.0 |
| `Weekly_Age_County_Gender_MPXV.csv` | Mpox, weekly | weekly | CC BY 4.0 |
| `Dengue_Daily.csv` | Dengue line list since 1998 | daily | CC0 |

The full list is in [`files.txt`](files.txt). Syndromes covered: influenza-like illness,
influenza, enterovirus, hand-foot-and-mouth disease, herpangina, COVID-19, acute upper
respiratory infection, other pneumonia, diarrhoea, varicella, scarlet fever and acute
haemorrhagic conjunctivitis.

## How it works

- [`scripts/snapshot.sh`](scripts/snapshot.sh) runs on a computer in Taiwan.
  Taiwan CDC's file server (`od.cdc.gov.tw`) does not accept connections from outside
  Taiwan, GitHub's servers included (tested 2026-12-14). The GitHub Actions workflow
  [`snapshot.yml`](.github/workflows/snapshot.yml) is therefore kept but disabled.
- Each file is requested with `If-Modified-Since`. On Tuesdays (UTC) every file is
  downloaded in full and compared by hash, which catches changes the server did not date.
- When a file's SHA-256 differs from the last stored version, the file is gzip-compressed
  and attached to a new **release** tagged `v<UTC timestamp>` (for example
  `v2026-12-15T012301Z`).
- The manifests are committed to this repository:
  - [`manifests/latest.tsv`](manifests/latest.tsv): the current version of each file;
  - [`manifests/index.tsv`](manifests/index.tsv): every stored version (append-only);
  - `manifests/runs/`: per-run details (HTTP status, `Last-Modified`, hashes) for runs
    that stored something or hit an error;
  - [`manifests/checks.tsv`](manifests/checks.tsv): one line per run.
- Release times and the commit history serve as public timestamps.

## Using the archive

**Data as available on date *D*.** For each file, take the last row of `manifests/index.tsv`
whose `captured_utc` is on or before *D*. Its `release_tag` and `asset` columns locate the file.

**Download** (GitHub CLI):

```sh
gh release download v2026-12-13T150215Z -R aakhmetz/taiwan-cdc-vintages -p 'RODS_Influenza_like_illness.csv.gz'
```

**Verify** a file against its manifest entry. The `sha256` column refers to the
uncompressed file:

```sh
gunzip -c RODS_Influenza_like_illness.csv.gz | sha256sum
```

## Caveats

- `captured_utc` is when the file was downloaded here, not when Taiwan CDC published it.
  The server's `Last-Modified` header is recorded alongside.
- The first snapshot, `v2026-12-13T150215Z`, was captured on a local computer at
  2026-12-13 15:02:15 UTC with the same procedure and uploaded on 2026-12-14. Its public
  timestamp is therefore the upload time.
- A failed download marks the run as failed and is retried the next day.
- GitHub may delay scheduled runs by up to an hour or more at busy times.

## Source and licences

Source: Taiwan Centers for Disease Control (衛生福利部疾病管制署), open data portal
<https://data.cdc.gov.tw>. Files are redistributed unmodified, gzip-compressed.

- Most files are dedicated to the public domain under CC0 1.0.
- `RODS_AcuteDiarrhea.csv`, `Weekly_Age_County_Gender_19SC.csv` and
  `Weekly_Age_County_Gender_MPXV.csv` are licensed under CC BY 4.0. Attribution: Taiwan CDC.

This archive is not affiliated with or endorsed by Taiwan CDC.
