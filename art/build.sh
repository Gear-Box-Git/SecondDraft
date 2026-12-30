#!/bin/sh
# Rebuild the art. No arguments: everything. Otherwise: art/build.sh hulls destroyer_lark
#   textures [plate windows noise rock dust dust_front ...]
#   hulls    [hull id ...]      rooms [part id or deck piece ...]    parts [part id ...]
#   icon     (icon.ico, icon.png and the starting picture, in game/ui)
#   craft    [fighter ...]      rocks [asteroid_1 ice_1 plate_1 hulk_1 ...]    bases [depot slip yard foundry]
set -e
here=$(cd "$(dirname "$0")" && pwd)
py=${ART_PYTHON:-/opt/art/bin/python}
if [ $# -gt 0 ]; then what=$1; shift; exec "$py" "$here/$what.py" "$@"; fi
for f in icon textures craft parts rooms hulls rocks bases; do echo "== $f"; "$py" "$here/$f.py"; done
