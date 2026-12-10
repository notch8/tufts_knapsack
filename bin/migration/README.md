# Migration tool

Temporary tooling for the MIRA migration (plan: notch8/tufts_knapsack#91, import format: #55). A
standalone Ruby program run by hand on your own machine, not inside Docker or the Rails app.
Deleted after cutover.

## Prepare a batch

Each batch Tufts delivers is a folder with a `metadata.csv` and a `manifest.csv`. Put them under
`tmp/migration/batches/` (git-ignored; never commit Tufts data) and prepare them in order, the
collections batch first:

```bash
bin/migration/prepare_sheet tmp/migration/batches/000
bin/migration/prepare_sheet tmp/migration/batches/001 --depositors tmp/migration/depositors.csv
```

It prints a report and writes `tmp/migration/out/<batch>.csv`, the one sheet every environment
imports. If pre-flight finds a problem it prints `Pre-flight: STOP` with the rows to fix, writes
nothing and exits nonzero.

| Option | Effect |
| --- | --- |
| `--depositors CSV` | `uid,email` pairs; each work's depositor uid becomes the user's email |
| `--migration-user EMAIL` | depositor for the placeholder uids listed in `config/mapping.yml` |
| `--out DIR` | where sheets go; parents are checked against every sheet already there |
| `--limit N` | only the first N works with everything under them, saved as `<batch>-firstN.csv`, for trial imports |
| `--profile YAML` | M3 profile to check against (default `config/metadata_profiles/m3_profile.yaml`; skipped with a warning when missing) |
| `--authorities DIR` | controlled lists shipped as config files (default `hyrax-webapp/config/authorities`) |
| `--vocabularies DIR` | lists kept in the database: download each from Dashboard > Controlled vocabularies (CSV or YAML) into this folder (default `tmp/migration/vocabularies`) |

## What it changes

- MIRA work types become Hyku models (`config/mapping.yml`); the MIRA type is kept in `tufts_work_type`.
- TEI, RCR and VotingRecord works are left out with everything under them (not migrating).
- `tufts` visibility becomes `authenticated`, including embargo and lease visibility.
- Each file set gets its `sha1` from `manifest.csv`.

## What stops a batch

Missing required values, file sets missing from either CSV, file sets with a file but no sha1, parents or
transcript targets that are not in this batch or an earlier sheet, unmapped depositors, unknown
models and unknown visibility. With a profile: fields the profile lacks for that model, missing
required fields, extra values in single-value fields, values not in a controlled list, and controlled
fields whose list was not loaded. File sets with no file in MIRA are listed and created without one.
Files under 4 KB are listed but do not stop the batch: they are not
in Fedora's folder copy and come by another route (#124).

## Copy the originals

After a batch's sheet is prepared, copy its files inside S3 from the drop bucket (#56) to the
repository bucket, so the import points at files already in place:

```bash
bin/migration/copy_originals tmp/migration/batches/001 --from s3://DROP_BUCKET/FEDORA_FOLDER --to s3://REPOSITORY_BUCKET --dry-run
bin/migration/copy_originals tmp/migration/batches/001 --from s3://DROP_BUCKET/FEDORA_FOLDER --to s3://REPOSITORY_BUCKET
```

It uses the AWS credentials and region in your environment (`AWS_PROFILE`, and `AWS_REGION=us-east-1`
for the Tufts buckets; the wrong region fails every file with `Http301Error`). Fedora keeps each file under its sha1,
so `--from` is the binary folder inside the drop bucket. Each file set gets its own copy at
`<file set id>/<uuid>`, recorded in `tmp/migration/out/copies/<batch>.csv`; the import reads the
key from there. S3 checks the copy's sha1 against the manifest (files over 5 GB are checked by
size). Running it again copies only what is not there yet.

It lists files missing from the drop bucket, including files under 4 KB, which Fedora keeps in its
database (#124), and exits nonzero if anything is missing or fails. `--dry-run` checks and reports
without copying; `--sheet` copies a `--limit` sheet's files; `--threads N` sets how many copies run
at once (default 8).

## Tests

```bash
cd bin/migration && rspec spec
```
