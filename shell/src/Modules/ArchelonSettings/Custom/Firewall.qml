// Privacy & Security › Firewall: ufw, incoming blocked and outgoing allowed. Its state is
// read from /etc/ufw/ufw.conf (ufw status itself needs root); changes ask for a password.
ToolCard {
    status: ["sh", "-c", "grep -q '^ENABLED=yes' /etc/ufw/ufw.conf 2>/dev/null && systemctl is-active -q ufw && echo on || echo off"]
    parse: text => text.trim() === "on"
        ? { state: "on", title: "On", lines: ["Nothing can connect to this computer unless you open a port. Everything it connects to is allowed."] }
        : { state: "warn", title: "Off", lines: ["Anything on your network can reach services running here."] }
    actions: [
        { label: "Turn on", run: ["pkexec", "ufw", "--force", "enable"], show: s => s.state !== "on" },
        { label: "Show the rules", run: ["sh", "-c", "pkexec ufw status verbose; echo; read -r -p 'Press Enter to close' _"], terminal: true, show: s => s.state === "on" },
        { label: "Turn off", run: ["pkexec", "ufw", "disable"], show: s => s.state === "on" }
    ]
}
