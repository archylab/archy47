// Privacy & Security › Secure Boot: archelon-secureboot (your own keys, Microsoft's kept
// for firmware). Preparing signs the boot files; turning it on happens in the firmware.
ToolCard {
    status: ["archelon-secureboot", "status"]
    parse: text => {
        const lines = text.split("\n").map(l => l.trim()).filter(l => l && l !== "Secure Boot");
        const on = /Secure Boot: on/.test(text);
        return { state: on ? "on" : "off", title: on ? "On" : "Off",
                 lines: lines.filter(l => !/^Secure Boot:/.test(l)).map(l => l.charAt(0).toUpperCase() + l.slice(1)) };
    }
    actions: [
        { label: "Prepare (sign the boot files)", run: ["archelon-secureboot", "prepare"], terminal: true, show: s => s.state !== "on" },
        { label: "Enrol your keys", run: ["archelon-secureboot", "enroll"], terminal: true, show: s => s.state !== "on" },
        { label: "Open the firmware settings", run: ["archelon-secureboot", "firmware"], terminal: true, show: s => s.state !== "on" }
    ]
}
