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

## Build timing

`make app` reads SwiftPM's `.build/release` path for standard builds. The former second SwiftPM invocation took about 5 seconds on [v1.1.0](https://github.com/n1snt/better-stats/actions/runs/46156087530). Custom build flags can still ask SwiftPM where it wrote the executable.

The [hosted SDK module cache trial](https://github.com/n1snt/better-stats/actions/runs/46164460879) used the same commit and Xcode 27.2 for both universal builds. SwiftPM took 125 seconds cold and 127 seconds after a successful 2-second restore of a 64 MiB archive. The release workflow does not use this cache.

The split-runner trials compared a single universal build with separate arm64 and x86_64 builds followed by `lipo`, signing and packaging. Both paths used the same commit within each run, passed the same mounted-DMG checks and shared a passing test job. The table measures workflow start to completion of the job that uploaded the verified DMG. Extra macOS job time excludes the shared test job.

| Hosted trial | Single runner build | Split runner build | Extra macOS job time |
|---|---:|---:|---:|
| [First](https://github.com/n1snt/better-stats/actions/runs/46165072875) | 4m 15s | 3m 12s | 56s |
| [Second](https://github.com/n1snt/better-stats/actions/runs/46165468920) | 3m 43s | 3m 43s | 2m 12s |

The split saved a minute once and tied on the repeat, while using more runner time both times. It remains a branch experiment.

The [hosted build and compression trial](https://github.com/n1snt/better-stats/actions/runs/46171617460) had substantial variation between macOS runners. On one MacBook Pro with Xcode 27.2 (27B52), two clean build-directory trials per path took 44.7–46.2 seconds serially and 43.0–43.3 seconds with icon compilation in parallel. Both produced a signed universal app targeting macOS 12. SwiftPM took about 1–2 seconds before reporting production compilation locally, versus 21–27 seconds in the hosted serial builds. The deprecated Xcode build system took 44.9 seconds locally with its equivalent linker flags, within the serial baseline range. The larger Xcode runner was unavailable for this personally owned repository.

LZFSE (`ULFO`) reduced the verified test DMG from 6.95 MB to 6.35 MB, but did not reliably speed up packaging: the two local runs took 15.9–17.0 seconds with LZFSE versus 14.0–16.2 seconds with the default zlib (`UDZO`). The hosted trial ran LZFSE second both times, so its timings do not separate compression from running after the first package. The hosted repeat was cancelled before it could complete. No benchmark assets were published as releases.
