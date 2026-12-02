// Lock & Login › Fingerprint: archelon-fingerprint (sudo, password dialogs, the lock
// screen; the password always works too).
ToolCard {
    status: ["archelon-fingerprint", "status"]
    parse: text => {
        const lines = text.split("\n").map(l => l.replace(/^[\s✓✗!·-]+/, "").trim()).filter(l => l && l !== "Fingerprint");
        const none = /none enrolled|No reader|no reader/i.test(text);
        const reader = /Reader/.test(text) && !/No reader/i.test(text);
        return { state: !reader ? "off" : none ? "" : "on", title: !reader ? "No reader" : none ? "Not set up" : "On",
                 lines: lines.map(l => l.replace(/\s{2,}/g, ": ")) };
    }
    actions: [
        { label: "Set up", run: ["archelon-fingerprint", "setup"], terminal: true, show: s => s.title === "Not set up" },
        { label: "Add a finger", run: ["archelon-fingerprint", "add"], terminal: true, show: s => s.state === "on" },
        { label: "Turn off", run: ["archelon-fingerprint", "off"], terminal: true, show: s => s.state === "on" }
    ]
}
