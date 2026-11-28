# How Network measures traffic

The default reader uses interface counters. **Process based** uses `nettop` to take one snapshot of process byte counters per sample. The first sample establishes a baseline. A process that exits between snapshots can leave traffic uncounted. With interface-based accounting, hiding **Top processes** or closing the popup stops process collection.

Usage totals survive relaunch. Scheduled resets follow local calendar boundaries and run on the next sample, so there is no extra timer while monitoring is paused. Choosing bits, changing a widget threshold, or enabling the VPN rate adjustment changes the displayed speed, not the stored byte totals.

**Public IP** and **Connectivity host** are off by default. Enabling Public IP contacts the service named in settings. A connectivity host is saved with Return; Better Stats does not send probes while you type. ICMP sends one ping per interval, and HTTP sends a HEAD request without cookies or redirects. Pause, sleep, or disabling the module stops both. The connectivity chart keeps gaps where a measurement is unavailable.

Connection details, enabled address/Wi-Fi alerts, and text widgets that need those details share updates from macOS. Better Stats does not scan nearby Wi-Fi networks. If macOS withholds the SSID or BSSID, its value stays unavailable.
