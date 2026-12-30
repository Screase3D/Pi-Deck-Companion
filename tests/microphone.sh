#!/bin/bash
# Records from a microphone that does not exist, with a real sound server.
#
#   tests/microphone.sh build/ui/tests/devices-test
#
# Needs pipewire, wireplumber and pipewire-bin.
set -euo pipefail
test=$(realpath "$1")
if [ -z "${PIDECK_OWN_BUS:-}" ]; then
    PIDECK_OWN_BUS=1 exec dbus-run-session -- "$0" "$test"
fi
# shellcheck source=tests/sound.sh
. "$(dirname "$0")/sound.sh"
python3 - "$work/tone.wav" <<'END'
import math, struct, sys, wave
with wave.open(sys.argv[1], "wb") as tone:
    tone.setnchannels(2)
    tone.setsampwidth(2)
    tone.setframerate(48000)
    tone.writeframes(b"".join(struct.pack("<h", int(9000 * math.sin(i * 440 * 2 * math.pi / 48000))) * 2 for i in range(48000 * 60)))
END
pw-play --target mouth "$work/tone.wav" 2>/dev/null &
sleep 1
PIDECK_MICROPHONE=1 QT_QPA_PLATFORM=offscreen timeout 60 "$test" recordsFromTheMicrophone || {
    pw-cat --version
    wpctl status || true
    tail -n 20 "$work"/*.log
    exit 1
}
