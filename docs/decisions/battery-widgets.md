# Battery widgets

The Battery icon and Battery details share the same charge, power-source state and time estimate as the popup. Changing their appearance or time format redraws the last reading; it does not open IOKit or read a new sample. An unknown charge shows `?` in the icon. A missing estimate is not zero minutes, and an adapter with unknown charging state is not labeled “not charging.”

The icon can include the charge percentage, time, both in either order, or the percentage inside the battery. The charger state is inside by default and takes precedence over an inside percentage. Additional text hides at full charge or during an optimized charging hold by default; this does not hide the charger or the icon itself. In Battery details, a two-line mode collapses to the percentage when there is no estimate.

Widget keys, defaults, sizes and charging behavior follow Stats `Kit/Widgets/Battery.swift` at `d57b39db`. Existing “Show details” and “Show percentage” preferences remain the fallback for users who have not selected a new mode. Backups validate the two widgets’ modes separately.
