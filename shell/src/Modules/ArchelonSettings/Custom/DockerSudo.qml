// Privacy & Security › Docker: by default docker asks for your password (sudo); without
// it, being in the docker group is root without a password. archelon-docker-sudoless.
ToolCard {
    status: ["sh", "-c", "command -v archelon-docker-sudoless >/dev/null && archelon-docker-sudoless status || echo none"]
    parse: text => {
        if (text.trim() === "none")
            return { state: "", title: "Docker isn't installed", lines: [] };
        const on = /: on/.test(text);
        return { state: on ? "warn" : "on", title: on ? "Docker without a password" : "Docker asks for your password",
                 lines: [on ? "Anything you run can control Docker, which is the same as root." : "Safer: docker goes through sudo."] };
    }
    actions: [
        { label: "Allow without a password", run: ["archelon-docker-sudoless", "on"], terminal: true, show: s => s.state === "on" },
        { label: "Ask for the password again", run: ["archelon-docker-sudoless", "off"], terminal: true, show: s => s.state === "warn" }
    ]
}
