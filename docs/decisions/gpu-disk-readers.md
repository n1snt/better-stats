# GPU and disk measurements

GPU automatic selection uses the busiest active accelerator with a valid utilization reading. A saved device or volume that is disconnected stays unavailable rather than silently substituting another one. Settings discover devices independently of whether their menu items are enabled.

Disk Arbitration invalidates the volume inventory on appearance, removal, rename and mount changes. Capacity uses `statfs`; on APFS we include the system's estimate of recoverable space when available and cache that estimate for a minute. Read and write activity belong to the physical driver: two APFS volumes on one drive share its readings, and ambiguous multi-drive volumes have no attributed rate. The first sample, a counter reset and a failed read are gaps, not idle periods. These choices follow [Stats' disk readers](https://github.com/exelban/stats/blob/d57b39db7720ddf5cb1a9f25638d008e742faffb/Modules/Disk/readers.swift).

Process scans only run for a visible Top processes section. Disk ranks system-wide process I/O, not I/O attributed to the selected volume. On Apple silicon the GPU reader ranks the selected accelerator's queue time, respecting the process interval on GPU sampling ticks. The GPU reader reports driver utilization, renderer, tiler and memory usage, not inferred ANE utilization or display FPS.

SMART uses the read-only `diskutil info -plist` result for the selected drive on a background queue. The query never enables SMART or writes to a device. The section is on by default for SMART-capable NVMe; ATA queries are opt-in. Drivers and macOS versions do not all supply the same fields. Missing status, temperature, wear and lifetime counters are never inferred from other drives or turned into zero.
