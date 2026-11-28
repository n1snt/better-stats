# Checks and releases

Only [GitHub Actions](../.github/workflows/checks.yml) builds and publishes releases. The [release skill](../.opencode/skills/release/SKILL.md) covers authorization, tags, recovery and verification.

| Job | What it does | If it fails |
|---|---|---|
| `source` | Resolves one commit and validates the version. On releases the tag must match the app version. | Check the ref and version before starting another run. |
| `test` | Runs `make test` on that commit. Runs alongside `build`. | Retry tests without rebuilding a successful app. |
| `build` | Builds and signs both architectures with hosted Xcode 27.2. Saves the app as an internal artifact with its executable permissions intact. | Retry the build and downstream jobs. |
| `package` | Takes the signed app from `build`. Creates a DMG, mounts it read-only, and checks the shortcut, layout, signature, versions and macOS 12 minimum on both architectures. | Retry packaging using the same app. |
| `publish` | Requires successful tests and packaging. Checks that the tag hasn't moved and verifies the DMG digest before and after upload. Only this job has write access. | Retry publishing using the same verified DMG. |

Pull requests run through `package`, never `publish`. A new tag (`v1.2.3` or `1.2.3`, not both) starts the full pipeline. Never move a release tag. The published asset is a universal DMG, ad-hoc signed and not notarized.

For transient failures, use `gh run rerun RUN_ID --failed` and `gh run watch RUN_ID --exit-status`. Artifacts are selected by ID from that workflow run. A new attempt that rebuilds an artifact gets a new ID; consumers use the ID from the successful producer. If an artifact has expired, rerun its producer and downstream jobs.

If a workflow fix landed after the tag, dispatch `gh workflow run checks.yml --ref main -f tag=EXISTING_TAG`. Recovery uses the existing tag for the app, tests and installer artwork, and the workflow's packaging driver. A published asset is never overwritten; a digest or ownership mismatch stops the job.

## Updating the app icon

Replace the editable `Resources/BetterStats.icon` with the updated asset of the same name. With Xcode 27.2 selected, run `sh scripts/build-icon.sh`, then commit the source and both generated files in `Resources/CompiledIcon/`. App builds copy those files before signing, so GitHub Actions does not need to run `actool` for each release. `Assets.car` contains the layered icon; `BetterStats.icns` is used by older macOS versions and the installer.
