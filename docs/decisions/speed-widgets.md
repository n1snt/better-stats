# Speed widgets

Network and Disk use Stats’ two-row, output-first Speed layout. Network starts with dots; Disk uses W and R. A direction can appear alone, and the old “Reverse order” setting still applies until an explicit direction order is chosen. Choosing one direction uses a single row. Turning off pictograms leaves the value visible.

Each direction has its own color. The value and pictogram have independent controls for when to use it. Activity starts at 1,024 bytes/s, independent of display units. Monochrome replaces the two direction colors, not the activity threshold. A missing rate stays unavailable even in pictogram-only mode. VoiceOver names the selected directions and includes units even when the visible text omits them.

Changing the layout reuses the current sample. The settings archive accepts only supported keys and typed choices for these two modules. Defaults and test fixtures follow `Kit/Widgets/Speed.swift` and `Modules/{Net,Disk}/config.plist` at Stats `d57b39db`.
