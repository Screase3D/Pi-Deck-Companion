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
work=$(mktemp -d)
trap 'kill $(jobs -p) 2>/dev/null || true; rm -rf "$work"' EXIT
export XDG_RUNTIME_DIR=$work/run XDG_STATE_HOME=$work/state XDG_CONFIG_HOME=$work/own
mkdir -m 700 "$XDG_RUNTIME_DIR"
# Without its part for Bluetooth, which wants a login on this machine. The
# first way is the one of version 0.5.
mkdir -p "$XDG_CONFIG_HOME/wireplumber/wireplumber.conf.d"
echo 'wireplumber.profiles = { main = { hardware.bluetooth = disabled } }' > "$XDG_CONFIG_HOME/wireplumber/wireplumber.conf.d/test.conf"
if [ -d /usr/share/wireplumber/main.lua.d ]; then
    cp -r /usr/share/wireplumber "$work/config"
    sed -i '/bluetooth/d' "$work/config/wireplumber.conf"
    export WIREPLUMBER_CONFIG_DIR=$work/config WIREPLUMBER_DATA_DIR=/usr/share/wireplumber
fi
pipewire 2>"$work/pipewire.log" &
sleep 1
wireplumber 2>"$work/wireplumber.log" &
sleep 2
node() { pw-cli create-node adapter "{ factory.name=support.null-audio-sink node.name=$1 media.class=$2 object.linger=true audio.position=[FL FR] }" >/dev/null; }
node mouth Audio/Sink
node ear Audio/Source/Virtual
sleep 1
pw-link mouth:monitor_FL ear:input_FL
pw-link mouth:monitor_FR ear:input_FR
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
