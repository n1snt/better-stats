# Checks and releases

Opening, reopening, updating or marking a pull request ready for review runs
`make test` and `make app`. Both checks must pass. The workflow uses the
[xcode-27 runner](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md)
with Xcode 27.2.

To release, push **one new tag** at the reviewed commit, either `v1.0.1` or
`1.0.1`. Use three decimal components with no leading zeros, prerelease suffix
or build metadata. Don't move tags, delete and reuse them, or push both spellings
of a version. Restrict who can create release tags in the repository rules.

The tagged source runs the tests and builds a universal Release app with
`make app`. Both bundle version fields use the tag without the optional `v`.
The workflow verifies the disk image, mounts it read-only, and checks the app’s signature, versions and macOS 12 deployment
target for both CPU architectures. A separate job with write access uploads
`Better-Stats-1.0.1-universal.dmg` to a draft GitHub Release, then publishes
it. Rerunning after an interrupted upload resumes the draft. Rerunning after
publication leaves the existing asset alone. No personal token or signing
secret is needed.

If the tag already exists and the release workflow itself needed fixing, run
`gh workflow run checks.yml --ref main -f tag=v1.0.1`. This uses the workflow
from `main`, but checks out, tests and packages the tagged source. Publish release
assets only through this workflow.

Packaging needs Python 3.9 or later. The script installs its pinned Finder layout
tools in a temporary environment. It renders the [installer artwork](../Resources/Installer/background.svg)
at two resolutions and saves the [window size and icon positions](../scripts/dmg-layout.py)
on the image. It doesn't need to control Finder or change Finder preferences.

To check the same package locally without creating a tag or release, from the
repository root run:

```sh
make test
scripts/release-package v1.0.1
hdiutil verify .build/releases/Better-Stats-1.0.1-universal.dmg
```

The release app is ad-hoc signed. It is not Developer ID signed or notarized.
