// Privacy & Security › AppArmor: confines the programs Arch ships profiles for. On after
// a restart once it's on the kernel command line (the hardening migration puts it there).
ToolCard {
    status: ["sh", "-c", "cat /sys/module/apparmor/parameters/enabled 2>/dev/null; systemctl is-enabled apparmor.service 2>/dev/null"]
    parse: text => {
        const [on, unit] = text.trim().split("\n");
        if (on === "Y")
            return { state: "on", title: "On", lines: ["Programs with a profile can only reach what it allows."] };
        if (unit === "enabled")
            return { state: "warn", title: "On from the next restart", lines: ["It's set up; restart to turn it on."] };
        return { state: "off", title: "Off", lines: ["archelon-update sets it up."] };
    }
}
