import QtQuick
import PiDeck

// What the card on the start page can tell in one line each. A line without
// anything to say stays away.
QtObject {
    id: lines

    readonly property var standard: ["assistant", "media", "timers", "controller", "findings", "network"]
    // As many fit below the readings or the day.
    readonly property int most: 3
    readonly property var chosen: Prefs.startLines.length > 0 ? Prefs.startLines.filter(id => names[id]) : standard
    readonly property var shown: chosen.filter(id => there(id)).slice(0, most)
    readonly property var names: ({
        assistant: { icon: "assistant", label: qsTr("AI on the deck") },
        media: { icon: "music", label: qsTr("What is playing") },
        timers: { icon: "timer", label: qsTr("Timer and alarm") },
        controller: { icon: "joystick", label: qsTr("Controller") },
        findings: { icon: "warning", label: qsTr("Findings and updates") },
        network: { icon: "wifi", label: qsTr("Network") },
        memory: { icon: "chip", label: qsTr("Memory") },
        storage: { icon: "drive", label: qsTr("SSD") },
        power: { icon: "bolt", label: qsTr("Power") },
        speaker: { icon: "bluetooth", label: qsTr("Bluetooth") }
    })
    readonly property var now: Daemon.snapshot
    readonly property var device: Bluetooth.devices.find(d => d.connected && d.kind !== "game") ?? null
    readonly property var model: Mind.models.find(m => m.id === (Mind.loaded || Mind.model)) ?? null
    readonly property bool offered: !!Daemon.update.offered

    function there(id: string): bool {
        switch (id) {
        case "assistant": return Daemon.assistant.level !== "off" && (Prefs.mindModel !== "" || Mind.state === "ready");
        case "media": return Player.available && Player.title !== "";
        case "timers": return Timers.list.length > 0 || Timers.alarmAt > 0;
        case "controller": return Controllers.names.length > 0;
        case "findings": return Daemon.findings.length > 0 || offered;
        case "network": return true;
        case "memory": return !!now.memory;
        case "storage": return !!now.disk;
        case "power": return typeof now.power?.total_w === "number";
        case "speaker": return device !== null;
        }
        return false;
    }
    function icon(id: string): string {
        if (id === "network")
            return Network.kind === "wifi" ? "wifi" : "link";
        if (id === "timers" && Timers.list.length === 0)
            return "alarm";
        return names[id]?.icon ?? "info";
    }
    function text(id: string): string {
        switch (id) {
        case "assistant": return model?.name ?? qsTr("AI on the deck");
        case "media": return Player.title;
        case "timers": return Timers.list.length > 0 ? Timers.list[0].label || qsTr("Timer") : qsTr("Alarm");
        case "controller": return Controllers.names[0] ?? "";
        case "findings": return offered ? qsTr("Pi-Deck %1 is there").arg(Daemon.update.offered.version ?? "") : qsTr("%n finding(s)", "", Daemon.findings.length);
        case "network": return Network.kind === "wifi" ? Network.name : Network.kind ? qsTr("Cable") : qsTr("No network");
        case "memory": return qsTr("Memory");
        case "storage": return qsTr("SSD");
        case "power": return qsTr("Power");
        case "speaker": return device?.name ?? "";
        }
        return "";
    }
    /// `time` only makes it look again.
    function value(id: string, time: var): string {
        switch (id) {
        case "assistant":
            if (Mind.busy)
                return Mind.phase === "listening" ? qsTr("listens") : Mind.phase === "speaking" ? qsTr("speaks") : qsTr("thinks");
            // How much of the memory it takes right now.
            return Mind.loaded !== "" ? qsTr("awake · %1").arg(Fmt.gigabytes(model?.memory ?? 0)) : Mind.name !== "" ? qsTr("hears its name") : qsTr("asleep");
        case "media": return Player.artist;
        case "timers": return Timers.list.length > 0 ? Fmt.countdown(Math.max(0, Math.round((Timers.list[0].ends - time.getTime()) / 1000))) : Fmt.soon(Timers.alarmAt);
        case "controller": return Controllers.charge >= 0 ? Fmt.percent(Controllers.charge) : "";
        case "network": return Network.address;
        case "memory": return Fmt.gigabytes(now.memory?.used_mb) + " / " + Fmt.gigabytes(now.memory?.total_mb);
        case "storage": return now.disk ? qsTr("%1 free").arg(Fmt.gigabytes(now.disk.total_mb - now.disk.used_mb)) : "";
        case "power": return Fmt.unit(now.power?.total_w, 1, "W");
        case "speaker": return (device?.battery ?? -1) >= 0 ? Fmt.percent(device.battery) : "";
        }
        return "";
    }
    // From 0 to 1, or less for lines without a bar.
    function share(id: string): real {
        switch (id) {
        case "memory": return now.memory ? now.memory.used_mb / now.memory.total_mb : -1;
        case "storage": return now.disk ? now.disk.used_mb / now.disk.total_mb : -1;
        }
        return -1;
    }
    function lively(id: string): bool { return id === "assistant" && (Mind.loaded !== "" || Mind.busy) || id === "media" && Player.playing || id === "timers" && Timers.list.length > 0; }
    // Something that can be done right there.
    function deed(id: string): string {
        switch (id) {
        case "assistant": return Mind.voice.installed && Mind.voice.parts ? "microphone" : "";
        case "media": return Player.playing ? "pause" : "play";
        }
        return "";
    }
    function deedName(id: string): string { return id === "assistant" ? qsTr("Talk") : Player.playing ? qsTr("Pause") : qsTr("Play"); }
}
