# dmgbuild settings. Coordinates are relative to the Finder window's content area.
files = ["build/Brim.app"]
symlinks = {"Applications": "/Applications"}
background = "Resources/dmg/background.png"
format = "UDZO"
window_rect = ((200, 120), (660, 400))
icon_size = 128
text_size = 14
icon_locations = {"Brim.app": (175, 207), "Applications": (485, 207)}
show_status_bar = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
default_view = "icon-view"
