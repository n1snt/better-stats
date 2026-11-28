# Threshold notifications

`AlertMonitor` consumes the same samples as the views. Creating it does not request notification permission or start a reader. Settings can call `UserAlertDelivery.requestPermission()` when a user explicitly enables notifications. The delivery adapter checks current system authorization before submitting each notification.

CPU total, system, user and available core clusters; RAM used, free and pressure; GPU usage; disk used; sensor temperature and fan speed; battery low/high; and a connected Bluetooth device’s lowest reported battery all use the same threshold observer. A missing sample breaks a pending streak but does not clear an active warning. Two consecutive samples at or past the threshold show one notification. One valid sample on the healthy side clears it. Free RAM, discharging battery and Bluetooth battery use the low-side comparison. The high battery warning only applies while charging on external power.

For network changes, the first known interface, local/public IP, SSID or probe outcome establishes a silent baseline. An interface or SSID change is immediate; an address change must persist for three sampling ticks. Connectivity counts actual probe outcomes (not bandwidth readings or repeated copies of one probe). No probe or public-IP request starts just because a notification is enabled. SSID may be unavailable on Macs where the OS redacts it.

The fixtures follow `Kit/module/notifications.swift` and the per-module `notifications.swift` files in Stats at `d57b39d`. `AlertMetric` owns the preference names and units used for the settings panel, observer and settings backup; editing a setting updates the live observer immediately. Sensor and Bluetooth IDs keep their own saved levels. Configured sensor IDs join the existing reader’s requested keys, even with the popup closed. Fan thresholds are fractions of maximum speed; a missing maximum is missing, not zero.

RAM swap compares the kernel’s used swap byte count (not swap-ins or total capacity) against 1–1024 Bytes, KB, MB, GB or TB. Units are decimal as in Stats. The default threshold is 1 GB, disabled. An unavailable swap read does not mean that swap usage dropped.

Importing a different app’s defaults domain is not covered.
