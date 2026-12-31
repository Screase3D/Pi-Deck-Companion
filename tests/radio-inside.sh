#!/bin/bash
# The part of tests/radio.sh that runs in the virtual machine:
#
#   radio-inside.sh pideck-session
#
# It installs programs and changes the network, so nowhere else.
# The logs belong to whoever runs this.
# shellcheck disable=SC2024
set -euo pipefail
cd "$(dirname "$0")"
scout=$(realpath "$1")
work=$(mktemp -d)
# Not where a normal user looks, and the program has to find it anyway.
iw=/usr/sbin/iw

# The cable belongs to the machine, and the other radios are routers.
sudo mkdir -p /etc/NetworkManager/conf.d
printf '[keyfile]\nunmanaged-devices=*,except:interface-name:wlan0\n' | sudo tee /etc/NetworkManager/conf.d/10-only-the-deck.conf > /dev/null
sudo apt-get -qq update
sudo apt-get -qq install -y --no-install-recommends iw hostapd network-manager wpasupplicant bluez iputils-ping \
    python3-venv polkitd curl > "$work/apt.log" 2>&1 || { tail -20 "$work/apt.log"; exit 1; }

# Whoever sits in front of the deck may ask for a scan.
sudo mkdir -p /etc/polkit-1/rules.d
sudo tee /etc/polkit-1/rules.d/10-radio-test.rules > /dev/null <<'RULE'
polkit.addRule(function(action) {
    if (action.id.indexOf("org.freedesktop.NetworkManager.") == 0)
        return polkit.Result.YES;
});
RULE

sudo modprobe mac80211_hwsim radios=4
sleep 2
sudo rfkill unblock all 2>/dev/null || true
mapfile -t cards < <("$iw" dev | awk '$1 == "Interface" { print $2 }' | sort)
[ ${#cards[@]} -ge 4 ] || { echo "no radios in this kernel"; "$iw" dev; exit 1; }
echo "radios: ${cards[*]}"

# The first one is the deck, the others are routers.
router() { # card, name and the rest of its settings
    local card=$1 name=$2
    shift 2
    sudo ip link set "$card" down
    sudo "$iw" dev "$card" set type __ap
    { printf 'interface=%s\ndriver=nl80211\nhw_mode=g\nssid2=P"%s"\n' "$card" "$name"; printf '%s\n' "$@"; } > "$work/$card.conf"
    sudo hostapd -B "$work/$card.conf" > "$work/$card.log" 2>&1 || { cat "$work/$card.log"; exit 1; }
}
sudo systemctl start NetworkManager
sleep 2
router "${cards[1]}" "Radio Lab" channel=6 ieee80211n=1 wmm_enabled=1 wpa=2 "wpa_key_mgmt=WPA-PSK SAE" rsn_pairwise=CCMP ieee80211w=1 wpa_passphrase=software-radio \
    bss_load_update_period=50 chan_util_avg_period=600
# The same name without a password.
router "${cards[2]}" "Radio Lab" channel=1
router "${cards[3]}" 'Fr\xc3\xbchst\xc3\xbcck \\ Bar' channel=11 wpa=1 wpa_key_mgmt=WPA-PSK wpa_pairwise=TKIP wpa_passphrase=software-radio
sudo ip address add 10.77.0.1/24 dev "${cards[1]}"

sudo nmcli connection add type wifi ifname "${cards[0]}" con-name lab ssid "Radio Lab" 802-11-wireless-security.key-mgmt wpa-psk 802-11-wireless-security.psk software-radio \
    ipv4.method manual ipv4.addresses 10.77.0.2/24 ipv4.never-default yes ipv6.method disabled > /dev/null
for try in 1 2 3 4 5 6; do
    sudo nmcli --wait 30 connection up lab && break
    [ "$try" -lt 6 ] || { nmcli device; sudo journalctl -u NetworkManager --no-pager | tail -30; exit 1; }
    sleep 4
done

python3 -m venv "$work/python"
"$work/python/bin/pip" -q install bumble==0.0.236
sudo modprobe hci_vhci
sudo systemctl start bluetooth
sudo "$work/python/bin/python" radio.py devices > "$work/devices.log" 2>&1 &
trap 'sudo pkill -f "radio.py devices" || true' EXIT
for _ in $(seq 20); do
    bluetoothctl show 2>/dev/null | grep -q 'Powered: yes' && break
    bluetoothctl power on > /dev/null 2>&1 || true
    sleep 1
done
bluetoothctl show | grep -E 'Controller|Powered' || { cat "$work/devices.log"; exit 1; }

"$iw" dev "${cards[0]}" scan dump > "$work/dump.txt" 2>&1 || true
sudo btmon > "$work/btmon.log" 2>&1 &
python3 radio.py listen "$scout" || {
    echo "--- what iw says"; cat "$work/dump.txt"
    echo "--- the devices"; tail -30 "$work/devices.log"
    echo "--- the chip"; grep -v "LE Extended Advertising Report\|LE Advertising Report" "$work/btmon.log" | grep -A400 "Create Connection" | head -260
    echo "--- BlueZ"; sudo journalctl -u bluetooth --no-pager | tail -15
    exit 1
}
