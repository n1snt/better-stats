# Read-only sensor settings

The Mini widget uses “Sensor to show”. The stack uses separately enabled sensor
keys, and the fan bar uses enabled physical fans with a valid maximum RPM.
Changing the popup's visible rows or charts does not change either widget.
Menu and popup fan units are independent, as in Stats.

“Stack order” moves enabled sensors across groups. `Sensors_stackOrder` stores
an ordered subset of enabled keys. Unranked keys follow in key order, so an
older configuration looks unchanged until reordered. Membership and order are
independent of hardware discovery: an unavailable sensor keeps its place
until explicitly removed. Backup import rejects duplicate, malformed or
unselected entries. Reordering changes presentation, not the set of readings.

SMC metadata is discovered on demand. The settings inventory can list names,
units and fan limits without taking live measurements or changing power history.
Selecting a single SMC sensor doesn't enumerate SMC keys or open an HID client.
An open popup, configured alerts and enabled widget entries share measurements.
Charts store missing samples as gaps; they do not start a second sampling loop.

On Apple silicon the optional HID reader uses the same read-only temperature
and voltage event fields as Stats. It caches service references and asks only
requested services for events. An unavailable event stays missing. If several
HID services share the same product name, their saved ID cannot distinguish
them; we omit ambiguous IDs rather than changing what a chart or alert measures.
On an M1 Pro with macOS 27.2.1, a read-only probe returned a NAND temperature
and no event for `als-temp`. This is not a compatibility test on other Macs.

Preference names come from Stats `Modules/Sensors/{settings,values,popup}.swift`
at `d57b39d`: `Sensors_unknown`, `Sensors_hid`, `Sensors_fanValue`,
`Sensors_popup_fanValue`, `sensor_<id>` and `sensor_<id>_popup`.
`sensor_<id>_chart` remembers an expanded chart. Stack voltage, current, power
and energy precision follows the reference's `formattedMiniValue`.

Fan speed writes, save-speed and synchronized fan control are **not implemented**.
Real control requires a signed helper, user authorization, lifecycle management
and restoration to automatic control. No helper is installed and no fan mode or
speed is changed by this implementation or its tests.
