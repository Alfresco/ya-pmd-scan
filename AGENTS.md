# AGENTS.md

## Purpose

A composite GitHub Action that runs [PMD](https://pmd.github.io/) on the files a pull request changes. It scans the merge base and the PR head, compares the issue counts, and fails the build when the PR adds issues. It is normally consumed through the `Alfresco/alfresco-build-tools/.github/actions/pmd` wrapper.

## Layout

- `action.yml`: the action. It checks out the repo and the ruleset repo (`Alfresco/pmd-ruleset` by default), downloads and verifies PMD, then runs the scripts below. Every scan step only runs on `pull_request` events.
- `delta-scan.sh`: lists changed files between the merge base and the PR head, runs PMD on both sides, and writes report paths and issue counts to `$GITHUB_ENV`.
- `create-summary.py`: builds the human-readable summary uploaded as the `PMD Summary (Human Readable)` artifact.
- `evaluate-status.sh`: fails the job when the new issue count is higher than the old one and `fail-on-new-issues` is `true`.
- `.github/workflows/ci.yml`: runs pre-commit, then scans this repo with the action itself on pull requests.
- `.github/workflows/release.yml`: on PR merge, tags and creates a GitHub Release when the PR has a `release/major`, `release/minor` or `release/patch` label. Uses the reusable release workflow from `alfresco-build-tools`.

## Development

- Run `pre-commit run --all-files` before committing. The hooks cover YAML/JSON/Markdown, actionlint, shellcheck, ruff and detect-secrets.
- There is no local test harness. The `test_scan` CI job is the end-to-end check, and it only runs on pull requests.
- Keep the PMD version and its SHA-256 digest in sync across the `action.yml` defaults and the `README.md` example.
- Pin third-party actions by commit SHA with the version as a trailing comment. `Alfresco/alfresco-build-tools` refs may stay on version tags.
- `.secrets.baseline` holds the detect-secrets filters (the PMD digest and SHA pins). Regenerate it with the same `--exclude-lines` patterns if detect-secrets starts flagging SHA pins.
