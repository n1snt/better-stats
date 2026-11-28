from pathlib import Path
import os

app = Path(defines["app"])
files = [str(app)]
symlinks = {"Applications": "/Applications"}
icon = str(app / "Contents/Resources/BetterStats.icns")
background = defines["background"]
format = "UDZO"
if os.environ.get("BENCHMARK_COMPRESSION") == "1":
    compression_level = 1
filesystem = "HFS+"

# Finder stores the outer window bounds, including the title bar above the artwork.
window_rect = ((140, 120), (620, 352))
default_view = "icon-view"
arrange_by = None
icon_size = 88
text_size = 14
label_pos = "bottom"
icon_locations = {app.name: (155, 148), "Applications": (465, 148)}
show_toolbar = False
show_status_bar = False
show_pathbar = False
show_sidebar = False
