// System › Rollback: archelon-rollback (btrfs snapshots before package changes and
// system fixes, on USB installs). Listing and restoring need root, so they run in a terminal.
ToolCard {
    status: ["sh", "-c", "command -v snapper >/dev/null && findmnt -no FSTYPE / | grep -q btrfs && echo yes || echo no"]
    parse: text => text.trim() === "yes"
        ? { state: "on", title: "Snapshots are on", lines: ["One is taken before every package change and system fix. Rolling back restores the system (not your files) after a restart."] }
        : { state: "", title: "No snapshots on this install", lines: ["Installs from the Archelon USB image (btrfs) have them."] }
    actions: [
        { label: "Show snapshots and roll back", run: ["sh", "-c", "archelon-rollback; echo; echo 'To restore one: archelon-rollback <number>'; exec bash"], terminal: true, show: s => s.state === "on" }
    ]
}
