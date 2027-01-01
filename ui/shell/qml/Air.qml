pragma Singleton
import QtQuick

// Words and signs for what the tools find in the air and in the network. Knows
// nothing of Fmt: two that need each other cannot be loaded.
QtObject {
    id: air

    readonly property string none: "–"
    function number(value: var, digits: int): string {
        return value === undefined || value === null || isNaN(value) ? none : Number(value).toLocaleString(Qt.locale(), "f", digits);
    }
    function unit(value: var, digits: int, name: string): string {
        const text = number(value, digits);
        return text === none ? none : text + " " + name;
    }

    // ------------------------------------------------------------- strength
    function dbm(value: var): string { return value === undefined || value === null ? none : "−" + Math.abs(Math.round(value)) + " dBm"; }
    // 0 to 1. Below -90 nothing works any more, above -40 nothing gets better.
    function share(value: var): real { return value === undefined || value === null ? 0 : Math.max(0.03, Math.min(1, (value + 92) / 50)); }
    function strength(value: var): string {
        return value === undefined || value === null ? qsTr("nothing") : value >= -55 ? qsTr("very good") : value >= -67 ? qsTr("good") : value >= -75 ? qsTr("usable") : qsTr("weak");
    }
    // How far away something with Bluetooth is. Walls count as well, so it is
    // no more than a word.
    function distance(value: var): string {
        return value === undefined || value === null ? qsTr("not to be heard") : value >= -52 ? qsTr("right here") : value >= -66 ? qsTr("close") : value >= -80 ? qsTr("in the area") : qsTr("far away");
    }
    function since(seconds: real): string { return seconds < 60 ? qsTr("just now") : seconds < 3600 ? qsTr("for %1 min").arg(Math.floor(seconds / 60)) : qsTr("for %1 h").arg(Math.floor(seconds / 3600)); }

    // ---------------------------------------------------------------- Wi-Fi
    function network(net: var): string { return net?.name ? net.name : qsTr("Hidden network"); }
    function security(kind: var): string {
        switch (kind) {
        case "open": return qsTr("Open");
        case "owe": return qsTr("Open, but encrypted");
        case "wep": return "WEP";
        case "wpa": return "WPA";
        case "wpa2": return "WPA2";
        case "wpa2-wpa3": return "WPA2 + WPA3";
        case "wpa3": return "WPA3";
        case "enterprise": return qsTr("Company");
        }
        return none;
    }
    function weak(kind: var): bool { return ["open", "wep", "wpa"].includes(kind); }
    function standard(net: var): string { return !net ? none : net.generation >= 4 ? "Wi-Fi " + net.generation : qsTr("older than Wi-Fi 4"); }
    function place(net: var): string { return !net ? none : qsTr("Channel %1").arg(net.channel) + " · " + (net.band === "2.4" ? number(2.4, 1) : net.band) + " GHz"; }
    function remark(entry: var): var {
        switch (entry.kind) {
        case "open": return { title: qsTr("No password"), text: qsTr("Everybody in reach can read along and use the network. Give it a password in the router.") };
        case "owe": return { title: qsTr("Encrypted, but open to all"), text: qsTr("Nobody reads along, but everybody may come in.") };
        case "wep": return { title: qsTr("WEP is broken"), text: qsTr("It has been cracked for twenty years. Choose WPA2 or WPA3 in the router.") };
        case "wpa": return { title: qsTr("WPA is outdated"), text: qsTr("Choose WPA2 or WPA3 in the router.") };
        case "wpa2": return { title: qsTr("WPA2 encrypts well"), text: qsTr("With a long password that is safe. WPA3 also protects against guessing it.") };
        case "wpa2-wpa3": return { title: qsTr("WPA3 for whoever knows it"), text: qsTr("Older devices still get in with WPA2.") };
        case "wpa3": return { title: qsTr("WPA3 only"), text: qsTr("The best there is at the moment.") };
        case "enterprise": return { title: qsTr("Everybody has an own login"), text: qsTr("As in companies and at universities.") };
        case "tkip": return { title: qsTr("Old encryption is still allowed"), text: qsTr("TKIP is weak and makes the Wi-Fi slow. Choose only AES or CCMP in the router.") };
        case "unprotected": return { title: qsTr("Anybody can throw devices out"), text: qsTr("Orders to disconnect are not checked. The setting is called PMF or Protected Management Frames.") };
        case "protected": return { title: qsTr("Nobody can throw devices out"), text: qsTr("The router signs its orders, also called PMF.") };
        case "wps": return { title: qsTr("WPS is switched on"), text: qsTr("Connecting by button or number is handy, but the number can be guessed. Switch it off if you do not need it.") };
        case "no-wps": return { title: qsTr("WPS is off"), text: qsTr("Nobody gets in by guessing a short number.") };
        case "trap": return { title: qsTr("The same name without a password"), text: qsTr("%1 calls itself like your Wi-Fi and lets everybody in. That may be a trap, do not connect to it.").arg(entry.about) };
        case "twin": return { title: qsTr("Another device has the same name"), text: qsTr("%1 is by another maker than your router. If it is not your repeater, take a closer look.").arg(entry.about) };
        case "no-twin": return { title: qsTr("Nobody pretends to be your Wi-Fi"), text: qsTr("All with its name belong together.") };
        }
        return { title: entry.kind, text: "" };
    }

    // ------------------------------------------------------------ Bluetooth
    readonly property var kinds: ({
        tracker: { icon: "tag", label: qsTr("Tracker") }, beacon: { icon: "pin", label: qsTr("Beacon") }, sensor: { icon: "thermometer", label: qsTr("Sensor") },
        phone: { icon: "phone", label: qsTr("Phone") }, computer: { icon: "computer", label: qsTr("Computer") }, headphones: { icon: "headphones", label: qsTr("Headphones") },
        speaker: { icon: "speaker", label: qsTr("Speaker") }, tv: { icon: "tv", label: qsTr("Television") }, watch: { icon: "watch", label: qsTr("Watch") },
        keyboard: { icon: "keyboard", label: qsTr("Keyboard") }, mouse: { icon: "mouse", label: qsTr("Mouse") }, controller: { icon: "joystick", label: qsTr("Controller") },
        health: { icon: "heart", label: qsTr("Health") }, home: { icon: "lamp", label: qsTr("Smart home") }, printer: { icon: "printer", label: qsTr("Printer") },
        router: { icon: "router", label: qsTr("Router") }, server: { icon: "server", label: qsTr("Server") }, camera: { icon: "camera", label: qsTr("Camera") }
    })
    function sign(thing: var, otherwise: string): string { return kinds[thing?.kind]?.icon ?? otherwise; }
    function kind(thing: var): string { return kinds[thing?.kind]?.label ?? ""; }
    // What somebody would call it who has it in front of them.
    function thing(one: var): string { return !one ? "" : one.name || one.label || kind(one) || one.maker || qsTr("Unknown device"); }
    function about(one: var): string {
        const parts = [one.name && one.label ? one.label : "", one.name || one.label ? kind(one) : "", one.maker].filter(p => p !== "" && p !== thing(one));
        return parts.length > 0 ? parts.filter((p, i) => parts.indexOf(p) === i).join(" · ") : one.random ? qsTr("changes its address") : one.address;
    }
    // The Bluetooth SIG has names for everything, these are the usual ones.
    readonly property var parts: ({
        "Device Information": qsTr("Device Information"),
        "Heart Rate": qsTr("Heart Rate"),
        "Battery": qsTr("Battery"),
        "Blood Pressure": qsTr("Blood Pressure"),
        "Current Time": qsTr("Current Time"),
        "Audio Stream Control": qsTr("Audio Stream Control"),
        "Volume Control": qsTr("Volume Control"),
        "Environmental Sensing": qsTr("Environmental Sensing"),
        "Device Name": qsTr("Device Name"),
        "Appearance": qsTr("Appearance"),
        "Battery Level": qsTr("Battery Level"),
        "Model Number": qsTr("Model Number"),
        "Serial Number": qsTr("Serial Number"),
        "Firmware Revision": qsTr("Firmware Revision"),
        "Hardware Revision": qsTr("Hardware Revision"),
        "Software Revision": qsTr("Software Revision"),
        "Manufacturer Name": qsTr("Manufacturer Name"),
        "Heart Rate Measurement": qsTr("Heart Rate Measurement"),
        "Pressure": qsTr("Pressure"),
        "Temperature": qsTr("Temperature"),
        "Humidity": qsTr("Humidity"),
        "Human Interface Device": qsTr("Human Interface Device"),
        "Generic Access": qsTr("Generic Access"),
        "Generic Attribute": qsTr("Generic Attribute")
    })
    function part(name: string): string { return parts[name] ?? name; }
    function reading(one: var): string {
        switch (one.kind) {
        case "temperature": return unit(one.value, 1, "°C");
        case "humidity": return unit(one.value, 0, "%");
        case "moisture": return unit(one.value, 0, "%");
        case "battery": return unit(one.value, 0, "%");
        case "pressure": return unit(one.value, 0, "hPa");
        case "light": return unit(one.value, 0, "lx");
        case "mass": return unit(one.value, 1, "kg");
        case "energy": return unit(one.value, 1, "kWh");
        case "power": return unit(one.value, 1, "W");
        case "voltage": return unit(one.value, 2, "V");
        case "dust": return unit(one.value, 0, "µg/m³");
        case "co2": return unit(one.value, 0, "ppm");
        case "tvoc": return unit(one.value, 0, "µg/m³");
        case "contact": return one.value > 0 ? qsTr("yes") : qsTr("no");
        case "button": return one.value > 0 ? qsTr("pressed") : none;
        }
        return number(one.value, 1);
    }
    function measure(kind: string): string {
        switch (kind) {
        case "temperature": return qsTr("Temperature");
        case "humidity": return qsTr("Humidity");
        case "moisture": return qsTr("Moisture");
        case "battery": return qsTr("Battery");
        case "pressure": return qsTr("Air pressure");
        case "light": return qsTr("Brightness");
        case "mass": return qsTr("Weight");
        case "energy": return qsTr("Energy");
        case "power": return qsTr("Power");
        case "voltage": return qsTr("Voltage");
        case "dust": return qsTr("Fine dust");
        case "co2": return "CO₂";
        case "tvoc": return "TVOC";
        case "contact": return qsTr("Triggered");
        case "button": return qsTr("Button");
        }
        return kind;
    }

    // ----------------------------------------------------------- connection
    function ms(value: var): string { return value === undefined || value === null ? none : unit(value, value < 10 ? 1 : 0, "ms"); }
    function verdict(kind: var): var {
        switch (kind) {
        case "good": return { word: qsTr("All good"), text: qsTr("Every part of the way answers quickly and nothing gets lost."), bad: false };
        case "near": return { word: qsTr("The Wi-Fi is the problem"), text: qsTr("Already on the way to the router something gets lost or takes too long. Go closer, or choose another channel."), bad: true };
        case "outside": return { word: qsTr("No internet"), text: qsTr("The router answers, but nothing behind it. Look at the router or ask your provider."), bad: true };
        case "names": return { word: qsTr("Names are not found"), text: qsTr("The way is free, but nobody turns names into addresses. That is the DNS server, often the router or a filter in your network."), bad: true };
        case "names-slow": return { word: qsTr("Names take long"), text: qsTr("Pages begin late because the DNS server is slow. Once they load, everything is fast."), bad: true };
        case "slow": return { word: qsTr("Slow behind the router"), text: qsTr("In your own network everything is fine. Somebody may be loading a lot, or it is the provider."), bad: true };
        case "portal": return { word: qsTr("A page is in the way"), text: qsTr("This Wi-Fi wants you to accept something first, as in a hotel. Open any page in the browser."), bad: true };
        }
        return { word: qsTr("Measuring …"), text: qsTr("A few seconds, then it is clear."), bad: false };
    }

    // Why there is nothing to see, by the topic of the source.
    function fault(topic: string, faults: var): string {
        const reason = String(faults[topic] ?? "");
        if (reason === "")
            return "";
        if (reason === "off")
            return topic === "blue" ? qsTr("Bluetooth is switched off.") : qsTr("The Wi-Fi is switched off.");
        if (reason.startsWith("no-card"))
            return qsTr("No Wi-Fi adapter found.");
        if (reason.startsWith("no-iw"))
            return qsTr("The program “iw” is missing. An update of Pi-Deck brings it.");
        if (reason.startsWith("no-bluetooth"))
            return qsTr("No Bluetooth adapter found.");
        if (reason.startsWith("no-network"))
            return qsTr("The deck is in no network.");
        if (reason.startsWith("missing"))
            return qsTr("The program “pideck-session” is missing.");
        return reason;
    }
}
