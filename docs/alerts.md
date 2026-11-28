# Threshold notifications

`AlertMonitor` consumes the same samples as the views. Creating it does not request notification permission or start a reader. Settings can call `UserAlertDelivery.requestPermission()` when a user explicitly enables notifications. The delivery adapter checks current system authorization before submitting each notification.

For CPU load, RAM utilization/free and fan speed, pass a fraction to `observe`; for temperature pass Celsius. A missing sample breaks a pending streak but does not clear an active warning. Two consecutive samples at or past the threshold show one notification. One valid sample on the healthy side clears it. RAM free uses the opposite comparison. Interface changes use the first known name as a silent baseline.

The fixtures follow `Kit/module/notifications.swift` and `Modules/{CPU,RAM,Sensors,Net}/notifications.swift` in Stats at `d57b39d`. Existing preference keys and the sensor menu levels are retained. Fan comparisons use a fraction of maximum speed rather than comparing raw RPM to a fraction. A missing maximum must be passed as missing, not zero.

Not covered by this alert engine: RAM pressure and swap alerts, network connectivity/IP/SSID changes, and importing a different app’s defaults domain. The caller owns settings UI, reader demand, and feeding available samples. The engine never infers loss of internet connectivity from a missing bandwidth sample.
