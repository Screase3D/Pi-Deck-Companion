#!/bin/bash
# Talks to the assistant on the deck through a microphone that does not exist
# and a real sound server. Fetches hearing and speaking first, about 600 MB.
#
#   tests/voice.sh target/debug
#
# Needs pipewire, wireplumber, pipewire-bin and espeak-ng.
set -euo pipefail
binaries=$(realpath "$1")
here=$(realpath "$(dirname "$0")")
if [ -z "${PIDECK_OWN_BUS:-}" ]; then
    PIDECK_OWN_BUS=1 exec dbus-run-session -- "$0" "$binaries"
fi
export XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}
# shellcheck source=tests/sound.sh
. "$here/sound.sh"
node speaker Audio/Sink
sleep 1
pw-metadata 0 default.configured.audio.source '{ "name": "ear" }' >/dev/null
pw-metadata 0 default.configured.audio.sink '{ "name": "speaker" }' >/dev/null
sleep 1
"$here/mind.py" "$binaries" --microphone || {
    wpctl status || true
    tail -n 20 "$work"/*.log
    exit 1
}
