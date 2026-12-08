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

## What it changes

- MIRA work types become Hyku models (`config/mapping.yml`); the MIRA type is kept in `tufts_work_type`.
- TEI, RCR and VotingRecord works are left out with everything under them (not migrating).
- `tufts` visibility becomes `authenticated`, including embargo and lease visibility.
- Each file set gets its `sha1` from `manifest.csv`.

## What stops a batch

Missing required values, file sets missing from either CSV, file sets with a file but no sha1, parents or
transcript targets that are not in this batch or an earlier sheet, unmapped depositors, unknown
models and unknown visibility. File sets with no file in MIRA are listed and created without one.
Files under 4 KB are listed but do not stop the batch: they are not
in Fedora's folder copy and come by another route (#124).

## Tests

```bash
cd bin/migration && rspec spec
```
