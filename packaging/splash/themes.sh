#!/bin/sh
# Puts the start screens together, a theme of Plymouth for each style. Each has
# only the pictures it needs, all of them go into what the kernel starts with.
#
#   packaging/splash/themes.sh DIRECTORY
set -eu
from=$(dirname "$0")
for style in strokes terminal bars; do
    name=pideck
    [ "$style" = strokes ] || name=pideck-$style
    to=$1/$name
    install -d "$to"
    case $style in
        strokes) install -m644 "$from/stroke.png" "$from/glow.png" "$from/pi.png" "$from/deck.png" "$from"/tick-*.png "$to/" ;;
        terminal)
            install -m644 "$from/stroke.png" "$from/ok.png" "$from/prompt.png" "$from/cursor.png" "$to/"
            install -Dm644 -t "$to/letters" "$from"/letters/*.png
            ;;
        bars) install -m644 "$from"/bar-*.png "$to/" ;;
    esac
    install -m644 "$from/pideck.script" "$to/$name.script"
    sed "s#themes/pideck\$#themes/$name#; s#themes/pideck/pideck#themes/$name/$name#; s#^style=.*#style=$style#" "$from/pideck.plymouth" > "$to/$name.plymouth"
    chmod 644 "$to/$name.plymouth"
done
