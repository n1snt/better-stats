# CPU and memory popups

The CPU detail read already returns aggregate and per-cluster frequency from the same residency delta. Show an installed cluster even when its reading is missing; an idle cluster has no measured MHz. The RAM legend uses the same app, wired, compressed and free shares as its summary ring. Swap remains a separate section.

Locking a top-process row pins the sampled process instance, not the PID or its old percentage. The unlocked rows continue to show the current ranking. A locked process that leaves the ranking shows a dash. Closing the popup drops its locks.

Stats offers a force-kill action. Better Stats only asks a user application to quit, after explicit confirmation. It captures a running application instance, checks the kernel birth time from the original CPU or RAM sample, and rechecks that both identities match after confirmation. It never signals by PID. Daemons, incomplete identities and Better Stats itself have no Quit action. A combined RAM row addresses its owner, not every process contributing to the footprint.
