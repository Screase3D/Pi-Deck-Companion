# shellcheck shell=bash
# A sound server with a microphone that does not exist: what is played to
# `mouth` arrives at `ear`. To be read by a test with a session bus of its own.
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
