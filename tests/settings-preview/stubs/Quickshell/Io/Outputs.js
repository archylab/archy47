.pragma library
// Made-up tool output for the preview, by command.
function forCommand(argv) {
    var c = (argv || []).join(" ");
    if (c.indexOf("ENABLED=yes") >= 0) return "on\n";
    if (c.indexOf("apparmor/parameters") >= 0) return "N\nenabled\n";
    if (c.indexOf("archelon-secureboot status") >= 0)
        return "\nSecure Boot\n\n  Secure Boot: off\n  firmware: its own keys set\n  your keys: not yet\n  kernel: unsigned boot entries\n";
    if (c.indexOf("archelon-fingerprint status") >= 0)
        return "\n  Fingerprint\n\n  ✓  Reader                 ElanTech Fingerprint Sensor\n  Your fingers   none enrolled\n  Used for       nothing yet\n";
    if (c.indexOf("archelon-docker-sudoless") >= 0) return "Sudoless Docker: off (docker asks for your password)\n";
    if (c.indexOf("archelon-update --status") >= 0)
        return '{"version":"0.8.0","system":"0.8.0","latest":"0.9.0","behind":3,"pending":0,"needed":true,"auto":true,"notesUrl":"https://example.com","warning":""}';
    if (c.indexOf("snapper") >= 0) return "yes\n";
    return "";
}
