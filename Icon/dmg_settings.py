# dmgbuild settings for the Midvox installer.
# Used by make_dmg.sh:   dmgbuild -s Icon/dmg_settings.py "Midvox" Midvox-1.0.dmg
# Paths are relative to the project root (make_dmg.sh runs there).
#
# The icon_locations below MUST match the icon centres baked into
# Icon/dmg_background.png (see Icon/make_dmg_background.py) — that's what keeps
# the arrow pointing exactly between the app and the Applications folder.

format = "UDZO"                       # compressed, read-only
files = ["Midvox.app"]
symlinks = {"Applications": "/Applications"}
background = "Icon/dmg_background.png"

# Window: top-left on screen at (200,120); content area 660 x 420 points.
window_rect = ((200, 120), (660, 420))
default_view = "icon-view"
icon_size = 128
text_size = 13
label_pos = "bottom"

icon_locations = {
    "Midvox.app":   (175, 238),
    "Applications": (485, 238),
}

# Clean installer window — no toolbar/sidebar/status bar.
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False
include_icon_view_settings = True
include_list_view_settings = False
arrange_by = None
