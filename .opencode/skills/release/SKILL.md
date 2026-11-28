---
name: release
description: Prepare, publish, retry or verify a Better Stats release. Use for version tags, DMGs and GitHub Releases.
---

# Better Stats releases

**Only GitHub Actions may build and publish a release.** Never build a release on a workstation, upload a local DMG, run a publish command with a personal token, or attach an artifact from another run. A failed workflow is a failed release. Fix the cause; don't bypass the failed job.

## Before tagging

1. Require explicit authorization to release a specific version. A request to prepare code, test CI or write release notes does not authorize a tag.
2. Confirm `origin` is `n1snt/better-stats`. Fetch `main` and tags. Check `git status --short --branch`, the exact commit requested, and `git rev-parse origin/main`. Stop if the source is dirty, unpublished, or the intended commit is unclear. Never include unreviewed changes just to make a release work.
3. Accept `MAJOR.MINOR.PATCH`, with no suffix or leading zeros. Check both version fields in the **target commit's** `Resources/Info.plist`. For new tags use `v` unless the user explicitly chose the bare spelling. Look up both spellings in remote tags and releases, including drafts. A network or permission error is not evidence of absence.
4. If a matching release exists, verify it and report it; do not replace it. If a tag exists, verify its **peeled commit** and reuse it for recovery. Do not push a second spelling, force-push, delete or move the tag. Stop on conflicts.

## Publish and observe

1. For a new release, create an annotated tag at the verified SHA. Push **only that tag** with an explicit refspec. The tag starts `.github/workflows/checks.yml`.
2. Identify the run by workflow, event, tag and commit. Watch it with `gh run watch RUN_ID --exit-status`. A successful test job, an artifact upload, or a draft is not a published release.
3. On failure, inspect `gh run view RUN_ID --log-failed`. For a transient failure, use `gh run rerun RUN_ID --failed`. Successful jobs and their artifact IDs are reused. Don't retry a deterministic failure unchanged or delete the failed run unless specifically asked.
4. If the workflow needed repair, land the fix through a PR. With the original release authorization still in force, run `gh workflow run checks.yml --ref main -f tag=EXISTING_TAG`. This uses the corrected workflow but tests and builds the tagged commit. If the **app source** must change, stop and get approval for a new version. Never quietly ship different source under an existing tag.

## Verify before reporting success

- Confirm the hosted `test`, `build`, `package` and `publish` jobs all succeeded and the remote tag still points at the intended commit.
- Inspect `gh api repos/n1snt/better-stats/releases/tags/TAG`. Require `draft: false`, the exact tag, and `github-actions[bot]` as both release author and asset uploader. Require one uploaded `Better-Stats-VERSION-universal.dmg` with a SHA-256 digest. The publish job compares it with the verified package job output.
- Report the release URL, DMG URL, run URL and source SHA. If any check is missing, report the blocker rather than calling the release successful.
