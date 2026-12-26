# The dmgbuild settings for the disk image. scripts/make-dmg.sh passes app_path and assets_dir.
# The icon positions must agree with the art in scripts/dmg-background.swift.
import os.path

app_path = defines["app_path"]
app_name = os.path.basename(app_path)

format = "UDZO"
compression_level = 9
filesystem = "HFS+"
files = [app_path]
symlinks = {"Applications": "/Applications"}

background = os.path.join(defines["assets_dir"], "background.tiff")
icon_locations = {app_name: (168, 190), "Applications": (472, 190)}

# The art is 640 x 400 points. The window is taller, because Finder counts the
# title bar (32) and, for some users, the path bar and the status bar (52).
window_rect = ((200, 140), (640, 400 + 32 + 52))
default_view = "icon-view"
icon_size = 128
text_size = 13
label_pos = "bottom"
arrange_by = None
show_icon_preview = False
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
include_icon_view_settings = True
include_list_view_settings = False
