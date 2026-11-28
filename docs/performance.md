# Comparing Release builds

See the [side-by-side benchmark](benchmark.md) for measured CPU and memory use with matching menu widgets. This page describes the measurement method and the earlier, unmatched smoke checks.

## Setup

Use Release bundles from the Better Stats revision under test (`make app`) and from `../stats` at `d57b39db7720ddf5cb1a9f25638d008e742faffb` (Stats scheme, Release). Use the same architecture and toolchain for both. Record both revisions, bundle versions, binary architectures, machine model, macOS build, power source and power mode.

Before collecting numbers, write down the **existing** profile for each app: enabled modules, visible widgets and their formats, every reader's update interval, network interface, sensor selection, process lists and history settings. Note the popup and its content. Match the actual work, not just the module names. Do not change user preferences, install helpers, or start fan control. If the configurations do not already match, or a feature has no equivalent, mark that comparison unavailable.

Run only one app at a time, on the same Mac under the same workload. Do not quit a user's app to make room for the other one. Use a dedicated test session if needed. Keep the screen awake. Keep logs of individual trials; alternate apps and report the median and range of at least three trials per phase.

## Collecting a trial

`Benchmarks/measure.py` uses Python 3 and macOS system calls; no pip packages, elevated privileges or automation permissions are needed. From the repo root:

```sh
python3 Benchmarks/measure.py --self-check
app='.build/Better Stats.app'  # repeat separately with the reference Release bundle
python3 Benchmarks/measure.py size "$app"
python3 Benchmarks/measure.py startup "$app"   # wait for the prompt, then launch manually
python3 Benchmarks/measure.py idle "$app"
(sleep 5; python3 Benchmarks/measure.py popup "$app")  # open popup during the delay
```

- **Startup:** Start with that app stopped and no competitor running. The observer waits for a manual launch, then reads cumulative counters at a target process age of 10 seconds. This captures early CPU and wakeups before detection. It is not launch-to-first-paint time. State whether caches were warm; treat first-run onboarding as a separate workload.
- **Idle:** Allow 30 seconds after startup for settling. Keep popups and settings closed; observe 60 seconds.
- **Popup:** Start the delayed command, open the same module's popup and keep it visible without interaction for all 60 seconds. Check visually; the observer does not control or detect the UI.

Each command prints one JSON record. To change the window, pass `--seconds N` and use the same value for both apps in that phase. Check `elapsed_s` against `requested_s`; discard interrupted runs or runs with substantial overshoot.

## What the numbers mean

| Field | Measurement |
| --- | --- |
| `cpu_s` | Process user + system CPU time over the window, converted from Mach ticks. For percent of one core, use `100 * cpu_s / elapsed_s`. |
| `footprint_end_bytes` | Kernel physical footprint at the endpoint, not RSS, average or peak memory. |
| `pkg_idle_wakeups` | Kernel-attributed package-idle wakeups over the window, not all timers, interrupts or context switches. Rates are counts divided by `elapsed_s`. A zero alone cannot establish that a platform accounts for this event. |
| `bundle_bytes` | Sum of regular file lengths in the `.app`, including bundled extensions; ignores symlinks, filesystem compression, metadata and external helpers. Not download size or allocated space. |

The observer reads `proc_pid_rusage(RUSAGE_INFO_V0)` for the exact main executable. Read failures stop the trial, rather than substituting zeros. Helpers, extensions running in separate processes, WindowServer and system-wide energy are outside the runtime counts. Record differences in packaging or off-process work before interpreting any difference.

## Smoke check on this Mac

2026-11-28, MacBookPro18,1, arm64, macOS 27.2.1 (26B131), system Python 3.9.6. Observed the **already-running installed** `/Applications/Stats.app`, version 2.12.7 (778), signed by Developer ID team `RP2S87B72W`, universal arm64/x86_64. This was **not** built from the pinned reference (`v3.1.1-8-gd57b39db`).

`python3 Benchmarks/measure.py idle /Applications/Stats.app --seconds 3` returned 3.003 s elapsed, 0.3010 CPU s, 177,194,064 bytes endpoint footprint, 1 package-idle wakeup and 17,626,300 bundle bytes. UI state, settings, update rates and background load were not verified. The `idle` label here selects delta accounting; it does not establish that the app was idle. No popup or startup measurement of the installed app was taken, and no competing UI was launched.

## First Better Stats run

On the same M1 Pro, the new arm64 Release app ran for 60 seconds with all four modules enabled, CPU and RAM at two seconds, and Network and Sensors at one second. No popup or settings window was opened. After five seconds to settle, the main process used **3.47 CPU seconds in 60.00 seconds** (5.8% of one core), with **42.6 MB** physical footprint at the end and one reported package-idle wakeup.

This was one run on a working desktop, with the installed Stats still running. It is a starting point. It does not show how much CPU the rewrite saves. The pinned reference built successfully; it still needs a separate matched runtime trial. Its arm64 Release bundle was 27.6 MB; the initial four-module Better Stats bundle was 1.6 MB. They contain different features.
