// System › Updates: archelon-update --status (signed releases of Archelon, and every
// package), with Update now in a terminal.
ToolCard {
    status: ["archelon-update", "--status"]
    parse: text => {
        const s = JSON.parse(text);
        const lines = ["Archelon " + s.system + (s.latest && s.latest !== s.system ? " · " + s.latest + " is out" : "")];
        if (s.warning)
            lines.push(s.warning);
        if (s.pending)
            lines.push(s.pending + " system " + (s.pending === 1 ? "fix waits" : "fixes wait") + " for the next update");
        lines.push(s.auto ? "Checked automatically" : "Checked when you ask");
        return { state: s.needed ? "warn" : "on", title: s.needed ? "An update is ready" : "Up to date", lines: lines, notes: s.notesUrl };
    }
    actions: [
        { label: "Update now", run: ["archelon-update"], terminal: true },
        { label: "What's new", run: s => ["xdg-open", s.notes], show: s => !!s.notes }
    ]
}
