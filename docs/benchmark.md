# Better Stats vs. Stats on an M1 Pro

**With menus closed, Better Stats used 16–24% less CPU and about 45% less RAM than Stats on this Mac.** Median of three matched 30-second trials per app/profile, at one update per second:

| Menu-bar profile | CPU, Stats → Better Stats (% of one core) | CPU saved | RAM, Stats → Better Stats (MiB) | RAM saved |
|---|---:|---:|---:|---:|
| CPU + RAM + Network | 5.69% → 4.79% | 0.89 points (15.7% less) | 46.2 → 25.3 | 21.0 MiB (45.3% less) |
| Same + one sensor | 7.57% → 5.76% | 1.81 points (23.9% less) | 52.5 → 29.0 | 23.5 MiB (44.8% less) |

RAM is the main process's physical footprint at the end of each window. Differences are relative to Stats and calculated before rounding. **Better Stats increased package-idle wakeups.** CPU also varied: in the second three-item pair Better Stats used **19% more CPU** (1.439 vs. 1.208 CPU seconds). These results are for two specific configurations on one working desktop, not factory defaults, a battery-life estimate or full feature parity.

## What ran

| | Better Stats | Stats |
|---|---|---|
| Version (build) | 1.0.1 (1.0.1), [`26060950`](https://github.com/n1snt/better-stats/commit/26060950ee08fd50b6079987f1f95cf4960ad49a) | 3.1.1 (858), [`d57b39db`](https://github.com/exelban/stats/commit/d57b39db7720ddf5cb1a9f25638d008e742faffb), eight commits after v3.1.1 |
| Source of binary | [Public CI release](https://github.com/n1snt/better-stats/releases/tag/v1.0.1), [publishing run](https://github.com/n1snt/better-stats/actions/runs/46147918349) | Existing Xcode **Stats** scheme Release product from the pinned reference checkout; source tree checked against that revision |
| Main executable | Universal arm64/x86_64 | Universal arm64/x86_64 |
| Original `.app` size | **5,887,606 bytes** | **27,628,302 bytes** |

Better Stats is **21,740,696 bytes (78.7%) smaller** by sum of regular file lengths before copying/re-signing for isolation. This includes embedded frameworks, extensions and helpers, skips symlinks and is not allocated disk space. Stats bundles modules and integrations Better Stats does not ship. The Better Stats download was `Better-Stats-1.0.1-universal.dmg` (3,921,246 bytes); its SHA-256 matched GitHub's asset digest `15f9fe13a4c8f2568b65859edcd1938f1ed89eecad8543aba932e57063e4435d`. No reference DMG size is compared.

**Machine (November 28, 2026):** MacBookPro18,1, Apple M1 Pro, 32 GiB RAM, macOS 27.2.1 (26B131), two displays, AC power, Low Power Mode off. Both apps ran natively; both arm64 slices target macOS 12.0 with SDK 27.2. One measured copy ran at a time. The user's installed Stats 2.12.7 (778) and Better Stats 1.0.1 were already running and were left alone. This was a working desktop, not an otherwise idle test machine.

Other work continued on that desktop. A capture harness ran at 18:44:15–25 IST, before the first timed launch at 18:45:20. A second capture, including compilation, ran 18:51:54–18:52:16. It overlapped three-item pair 3: Better Stats' menu-only window (18:51:37–18:52:07) and Stats' startup window (18:52:07–18:52:17). The entire pair was excluded from both medians and repeated, not just the affected app or the slower result. Other file edits and isolated Swift typechecks were possible. Their CPU time is not charged to these PIDs, but competition for CPU, changed system load displayed by the widgets, network traffic and wakeup attribution can affect results.

## Profiles

| Module | 3-item menu | 4-item menu | Refresh |
|---|---|---|---|
| CPU | Mini, labelled, total % | Same | 1 s |
| RAM | Mini, labelled, used % | Same | 1 s |
| Network | Speed, two rows, directional arrows, automatic byte/s units, `en0` (Wi-Fi) | Same | 1 s |
| Sensors | Off | Mini, `Tp09` (CPU efficiency core 1 temperature) only | 1 s when on |

One widget per enabled module; not paused or combined. No top-process rows (CPU, RAM, Network set to 0), no alerts, no external IP lookup or connectivity probe. CPU/RAM graph history capacity 180 samples; Network 180. All other reference modules were set off. Match means **the same requested menu output**, not identical internal work. The reference initializes readers even for some disabled modules, maintains a local database and collects a broader sensor inventory; Better Stats' closed-popup path can read just the selected key. These are full-app costs, not isolated reader benchmarks.

**Isolation and checks.** Both full bundles were copied and ad-hoc re-signed under disposable IDs. The reference widget-suite prefix and embedded login-item/extension IDs were also isolated. Each app/profile had a temporary home (`HOME` and `CFFIXED_USER_HOME`); application support, including the reference `Stats/lldb` database and Better Stats network totals, went there. Preferences were imported into the disposable domains, not passed as launch flags: the reference `Store` reads its persistent domain. Its `setupProcess` key was present, `update-interval` was `Never`, and no login-migration or saved fan-mode keys were seeded. There was no registered/legacy Stats fan helper. No helper, fan control, login item or production preference change was needed.

Preflight launches inspected the apps' own AppKit status buttons and visible windows. Both had exactly the specified three/four widgets, no open settings or popup, and read back 1 s for the configured intervals. In the four-item pilot, Better Stats' accessible sensor value was `63°`; Stats enabled `Sensors: Mini` and recorded `Tp09` at 62.73 °C in its private database. Its reader log confirmed the one-second CPU load, RAM usage, Network usage and Sensors timers. A sensor label without a successful reading was not counted as a match.

## Measurement

[`Benchmarks/measure.py`](../Benchmarks/measure.py) passed its self-check under system Python 3.9.6. It looks up the exact executable path, reads Darwin `proc_pid_rusage(RUSAGE_INFO_V0)` and checks process identity at the end. CPU is user + system CPU seconds converted from Mach ticks; memory is **endpoint physical footprint**, not peak, RSS or an average. Wakeups are kernel-attributed **package-idle** wakeups, not total timers or context switches. None of these counts includes WindowServer, other apps, or a separate helper process.

Three retained independent launches per app/profile. The order of the initial three pairs was Better Stats → Stats, Stats → Better Stats, Better Stats → Stats. The three-item replacement pair ran Stats → Better Stats. Binary caches were warm after preflight; private support directories were reused. The observer started before launch. **Startup** covers the first 10 s of process life (includes early sampling; not time to first paint). **Menu-only** covers the following 30 s starting at approximately age 15 s, with settings and popups closed. Neither phase used an in-process probe. The display and system were kept awake for the trials; no benchmark was run against either installed app.

## Startup and wakeups

In the first 10 s with three modules, median CPU time fell from **1.618 s to 0.900 s** (44% less) and footprint from **46.0 to 25.0 MiB**. With four modules, CPU time fell from **1.759 s to 1.022 s** (42% less) and footprint from **51.8 to 28.6 MiB**. No cold disk-cache flush, first-run onboarding or launch-to-interactive timing was attempted.

During the 30 s menu-only trials, median package-idle wakeups **rose from 0 to 16** with three modules and **from 0 to 12** with four. The startup medians were 0 → 4 and 1 → 3, respectively. The small counts and changing background load do not support translating this into watts or battery runtime.

## RAM popup open

Separate launches used the three-item profile, RAM popup visible, with usage history, memory pressure and swap, and no process rows. A small driver loaded **only for this phase** sent the normal RAM status button action after startup, confirmed a visible, non-occluded RAM panel after 3 s, and listened for occlusion/close events during the next 30 s. It did not simulate measurements or periodically redraw the UI. These are each app's real popup layouts, not pixel-identical workloads.

**One valid pair only:** **1.868 → 0.924 CPU seconds**, **53.1 → 35.2 MiB**, and **2 → 4 package-idle wakeups** (Stats → Better Stats; both windows 30.005 s). One Better Stats launch did not show a visible RAM panel and two Stats attempts failed the occlusion check. No median or general popup saving is claimed; repeated work on the shared desktop made verification unreliable.

## Individual trials

Each cell lists the retained trials in order (pairs 1, 2, 4 for three items; 1, 2, 3 for four). CPU seconds are not wall seconds; `100 × CPU seconds / elapsed seconds` is percent of one core. All retained startup windows were within 0.010 s of 10 s, and all menu-only windows within 0.006 s of 30 s.

| Phase / menu items | App | CPU seconds | End footprint (MiB) | Package-idle wakeups |
|---|---|---:|---:|---:|
| Menu only / 3 | Stats | 1.7071, 1.2084, 2.1191 | 46.33, 46.20, 45.92 | 2, 0, 0 |
| | Better Stats | 1.3395, 1.4387, 1.9579 | 25.25, 25.11, 34.99 | 12, 31, 16 |
| Menu only / 4 | Stats | 2.2713, 2.2059, 3.1232 | 52.52, 52.20, 56.64 | 0, 0, 1 |
| | Better Stats | 1.8228, 1.7278, 1.6409 | 29.22, 28.11, 29.00 | 12, 12, 19 |
| Startup / 3 | Stats | 1.6364, 1.4993, 1.6180 | 46.11, 46.03, 45.84 | 0, 0, 0 |
| | Better Stats | 0.7834, 0.9001, 0.9356 | 24.33, 24.95, 25.24 | 2, 5, 4 |
| Startup / 4 | Stats | 1.8877, 1.6866, 1.7590 | 51.84, 51.94, 51.31 | 0, 1, 2 |
| | Better Stats | 0.9882, 1.0222, 1.0548 | 28.67, 27.99, 28.63 | 3, 3, 2 |

Excluded three-item pair 3 (CPU s / MiB / wakeups): menu-only Stats `1.7921 / 46.14 / 1`, Better Stats `1.2333 / 25.00 / 8`; startup Stats `1.4531 / 46.08 / 0`, Better Stats `0.8654 / 24.94 / 10`. The less favourable replacement was retained. No other menu-only or startup pair was dropped.
