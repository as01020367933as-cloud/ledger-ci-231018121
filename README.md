# Payment Ledger CI

[![Payment Ledger CI](https://github.com/as01020367933as-cloud/ledger-ci-231018121/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/as01020367933as-cloud/ledger-ci-231018121/actions/workflows/ci.yml)

A Bash pipeline that validates simulated payment transactions and generates a Markdown audit report. GitHub Actions runs the same checks on pull requests to `main` and publishes the report after they pass.

**Operating Systems assignment** · Maintainer ID `231018121` · High-value threshold **over $550 USD**

## Quick start

Use Bash on Ubuntu or Ubuntu under WSL. The scripts use standard Linux utilities including `grep`, `cut`, `head`, `sort`, and `diff`.

```bash
git clone https://github.com/as01020367933as-cloud/ledger-ci-231018121.git
cd ledger-ci-231018121
./scripts/check_ledger.sh
./scripts/generate_ledger.sh batches
```

Run both scripts from the repository root. A successful check ends with `RESULT: ALL CHECKS PASSED!` and exits with code `0`. If a check fails, the checker exits with code `1` and prints a failure summary to stderr.

To save a local copy, run `./scripts/generate_ledger.sh batches > REPORT.md`. Git ignores the generated file.

## Reading the report

The [first batch](batches/batch1.csv) and [second batch](batches/batch2.csv) produce the following results with transaction `TX2006` included.

| Category | Transactions | Approved volume | Issues | Audit status |
| --- | ---: | ---: | ---: | --- |
| Electronics | 3 | $1,500 | 1 | REVIEW |
| Food | 3 | $205 | 1 | REVIEW |
| Software | 3 | $1,670 | 1 | REVIEW |
| Travel | 2 | $840 | 1 | REVIEW |
| **Total** | **11** | **$4,215** | **4** | |

**6 transactions exceed $550.** The high-value count includes every status. For example, `TX1002` is a flagged $1,200 payment. It counts as both high-value and an issue, and contributes $0 to approved volume.

### Input format

Each batch is a headerless CSV with four fields in order, `TX_ID,CATEGORY,STATUS,AMOUNT`.

```csv
TX1001,electronics,APPROVED,450
TX1002,travel,FLAGGED,1200
TX1004,electronics,DECLINED,920
```

- Transaction IDs and categories must be nonempty. Fields cannot contain commas.
- Only `APPROVED` amounts contribute to approved volume. Each `FLAGGED` or `DECLINED` transaction counts as one issue.
- A category receives `REVIEW` if it has any issues and `CLEAR` otherwise.
- Amounts are positive whole US dollars. Individual amounts and the cumulative approved total must fit in a signed 64-bit integer.
- The assignment sets the threshold to `500 + (last digit of student ID × 50)`. For ID `231018121`, this gives $550. An amount of exactly $550 is excluded.

## How CI works

The [workflow](.github/workflows/ci.yml) runs the required `ledger-ci-gate` job on Ubuntu for pull requests targeting `main` and pushes to `main`.

1. **Validate.** The [quality checker](scripts/check_ledger.sh) checks the repository structure, Bash syntax and executable permissions, scans for credential markers, validates production CSV rows, and compares a generated sample report with the expected output.
2. **Generate.** The [report generator](scripts/generate_ledger.sh) reads every CSV in `batches/`, sorts the category breakdown alphabetically, and writes `REPORT.md`. The workflow prints the report and appends it to the GitHub Actions job summary.
3. **Publish.** The workflow uploads `REPORT.md` as the `payment-ledger-report` artifact. Open a [successful workflow run](https://github.com/as01020367933as-cloud/ledger-ci-231018121/actions/runs/49794358415) to review the summary or download the artifact while it is available.

### Reproduce the sample test

The generator accepts a directory argument and defaults to `batches/`. To compare the [five-row sample](tests/sample_batches/sample.csv) with the [expected report](tests/expected_output.txt), run this command in Bash.

```bash
diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt
```

An exact match produces no diff. The full checker also verifies that the generator itself exited successfully.

## Branch protection in practice

The **Protect Main** ruleset requires a pull request, an up-to-date branch, and a passing `ledger-ci-gate` check before merging.

| Pull request | Change | Evidence |
| --- | --- | --- |
| [#1 · Build the pipeline](https://github.com/as01020367933as-cloud/ledger-ci-231018121/pull/1) | Added the ledger scripts, fixtures, and reporting workflow. | [Merged implementation](https://github.com/as01020367933as-cloud/ledger-ci-231018121/commit/534a701a3a8749270fe2a47bae874ab301219209) |
| [#2 · Test the gate](https://github.com/as01020367933as-cloud/ledger-ci-231018121/pull/2) | A fake credential marker and an invalid CSV row blocked the merge. Removing both and adding `TX2006` restored the passing check. | [Failed run](https://github.com/as01020367933as-cloud/ledger-ci-231018121/actions/runs/49793129587) → [Passing run](https://github.com/as01020367933as-cloud/ledger-ci-231018121/actions/runs/49794036320) |
