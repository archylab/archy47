pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import qs.Services

// Printers through CUPS's own command-line tools (lpstat, lpoptions, lpinfo, lpadmin, lp,
// cancel, cupsenable/cupsdisable, cupsaccept/cupsreject): it was the dms daemon's cups
// service. cupsAvailable is true while the scheduler answers (`lpstat -r`). There are no
// change events: the state is re-read while Settings › Printers is open (refCount) and
// after each action.
Singleton {
    id: root
    readonly property var log: Log.scoped("CupsService")

    property int refCount: 0

    onRefCountChanged: {
        if (refCount > 0)
            checkAvailable();
    }

    Timer {
        interval: 5000
        repeat: true
        running: root.refCount > 0 && root.cupsAvailable
        onTriggered: root.getState()
    }

    property var printerNames: []
    property var printers: []
    property string selectedPrinter: ""
    property string expandedPrinter: ""

    property bool cupsAvailable: false
    property bool stateInitialized: false

    property var devices: []
    property var ppds: []
    property var printerClasses: []

    readonly property var filteredDevices: {
        if (!devices || devices.length === 0)
            return [];
        const bareProtocols = ["ipp", "ipps", "http", "https", "lpd", "socket", "beh", "dnssd", "mdns", "smb", "file", "cups-brf"];

        // First pass: filter out invalid/bare protocol entries
        const validDevices = devices.filter(d => {
            if (!d.uri)
                return false;
            const uriLower = d.uri.toLowerCase();
            for (let proto of bareProtocols) {
                if (uriLower === proto || uriLower === proto + ":")
                    return false;
            }
            if (d.class === "network" && d.info === "Backend Error Handler")
                return false;
            return true;
        });

        // Second pass: prefer IPP over LPD for the same printer
        // _printer._tcp (LPD) doesn't work well with driverless printing
        // _ipp._tcp or _ipps._tcp (IPP) should be preferred
        const ippDeviceHosts = new Set();
        for (const d of validDevices) {
            if (!d.uri)
                continue;
            // Extract hostname from dnssd URIs like dnssd://Name%20[mac]._ipp._tcp.local
            const ippMatch = d.uri.match(/dnssd:\/\/[^/]*\._ipps?\._tcp/);
            if (ippMatch) {
                // Extract the unique identifier (usually MAC address in brackets)
                const macMatch = d.uri.match(/\[([a-f0-9]+)\]/i);
                if (macMatch)
                    ippDeviceHosts.add(macMatch[1].toLowerCase());
            }
        }

        // Filter out _printer._tcp devices when we have _ipp._tcp for the same printer
        return validDevices.filter(d => {
            if (!d.uri)
                return true;
            // If this is an LPD device, check if we have an IPP alternative
            if (d.uri.includes("._printer._tcp")) {
                const macMatch = d.uri.match(/\[([a-f0-9]+)\]/i);
                if (macMatch && ippDeviceHosts.has(macMatch[1].toLowerCase())) {
                    return false; // Skip LPD device, we have IPP
                }
            }
            return true;
        });
    }

    function decodeUri(str) {
        if (!str)
            return "";
        try {
            return decodeURIComponent(str.replace(/\+/g, " "));
        } catch (e) {
            return str;
        }
    }

    function getDeviceDisplayName(device) {
        if (!device)
            return "";
        let name = "";
        if (device.info && device.info.length > 0) {
            name = decodeUri(device.info);
        } else if (device.makeModel && device.makeModel.length > 0) {
            name = decodeUri(device.makeModel);
        } else {
            return decodeUri(device.uri);
        }
        if (device.ip)
            return name + " (" + device.ip + ")";
        return name;
    }

    function getDeviceSubtitle(device) {
        if (!device)
            return "";
        const parts = [];
        switch (device.class) {
        case "direct":
            parts.push(I18n.tr("Local", "adjective, directly attached printer device class"));
            break;
        case "network":
            parts.push(I18n.tr("Network", "printer device class, a network printer"));
            break;
        case "file":
            parts.push(I18n.tr("File"));
            break;
        default:
            if (device.class)
                parts.push(device.class);
        }
        if (device.location)
            parts.push(decodeUri(device.location));
        return parts.join(" • ");
    }

    function suggestPrinterName(device) {
        if (!device)
            return "";
        let name = device.info || device.makeModel || "";
        name = name.replace(/[^a-zA-Z0-9_-]/g, "-").replace(/-+/g, "-").replace(/^-|-$/g, "");
        return name.substring(0, 32) || "Printer";
    }

    function getMatchingPPDs(device) {
        if (!device || !ppds || ppds.length === 0)
            return [];
        const isDnssd = device.uri && (device.uri.startsWith("dnssd://") || device.uri.startsWith("ipp://") || device.uri.startsWith("ipps://"));
        if (isDnssd) {
            const driverless = ppds.filter(p => p.name === "driverless" || p.name === "everywhere" || (p.makeModel && p.makeModel.toLowerCase().includes("driverless")));
            if (driverless.length > 0)
                return driverless;
        }
        if (!device.makeModel)
            return [];
        const makeModelLower = device.makeModel.toLowerCase();
        const words = makeModelLower.split(/[\s_-]+/).filter(w => w.length > 2);
        return ppds.filter(p => {
            if (!p.makeModel)
                return false;
            const ppdLower = p.makeModel.toLowerCase();
            return words.some(w => ppdLower.includes(w));
        }).slice(0, 10);
    }

    property bool loadingDevices: false
    property bool loadingPPDs: false
    property bool loadingClasses: false
    property bool creatingPrinter: false

    signal cupsStateUpdate

    Component.onCompleted: checkAvailable()

    // Runs a CUPS tool; callback(output, ok). The tools print their errors on stderr, so
    // the output ends with it (2>&1) for the error toasts.
    function _cups(argv, callback, timeoutMs) {
        Proc.runCommand(null, ["sh", "-c", 'LC_ALL=C "$@" 2>&1', "cups"].concat(argv), (output, exitCode) => {
            if (callback)
                callback(output || "", exitCode === 0);
        }, 0, timeoutMs || 15000);
    }

    function _action(argv, failText, after, okText) {
        _cups(argv, (output, ok) => {
            if (!ok) {
                ToastService.showError(failText, output.trim().split("\n").pop() || "");
                return;
            }
            if (okText)
                ToastService.showInfo(okText);
            if (after)
                after();
        });
    }

    function checkAvailable() {
        _cups(["lpstat", "-r"], (output, ok) => {
            const was = root.cupsAvailable;
            root.cupsAvailable = ok && /scheduler is running/.test(output);
            if (root.cupsAvailable && (!was || !root.stateInitialized) && root.refCount > 0) {
                root.stateInitialized = true;
                root.getState();
            }
        }, 5000);
    }

    // lpoptions prints the printer's attributes as key=value, values quoted with ' or "
    // or with backslash escapes.
    function parseOptions(line) {
        const out = {};
        let i = 0;
        const n = line.length;
        while (i < n) {
            while (i < n && line[i] === " ")
                i++;
            let key = "";
            while (i < n && line[i] !== "=" && line[i] !== " ")
                key += line[i++];
            let value = "";
            if (line[i] === "=") {
                i++;
                let quote = "";
                while (i < n && (quote || line[i] !== " ")) {
                    const c = line[i];
                    if (c === "\\" && i + 1 < n) {
                        value += line[i + 1];
                        i += 2;
                        continue;
                    }
                    if (!quote && (c === "'" || c === '"')) {
                        quote = c;
                    } else if (quote && c === quote) {
                        quote = "";
                    } else {
                        value += c;
                    }
                    i++;
                }
            }
            if (key)
                out[key] = value;
        }
        return out;
    }

    function getState() {
        if (!cupsAvailable)
            return;
        const script = 'for p in $(lpstat -e 2>/dev/null); do printf "@@%s\\n" "$p"; lpoptions -p "$p" 2>/dev/null; echo; done';
        _cups(["sh", "-c", script], (output, ok) => {
            const list = [];
            let cur = null;
            for (const line of output.split("\n")) {
                if (line.startsWith("@@")) {
                    cur = {
                        "name": line.substring(2)
                    };
                    list.push(cur);
                } else if (cur && line.trim()) {
                    const o = root.parseOptions(line.trim());
                    const states = {
                        "3": "idle",
                        "4": "processing",
                        "5": "stopped"
                    };
                    cur.uri = o["device-uri"] || "";
                    cur.state = states[o["printer-state"]] || "idle";
                    cur.stateReason = (o["printer-state-reasons"] || "none").split(",")[0];
                    cur.location = o["printer-location"] || "";
                    cur.info = o["printer-info"] || "";
                    cur.makeModel = o["printer-make-and-model"] || "";
                    cur.accepting = o["printer-is-accepting-jobs"] !== "false";
                }
            }
            root.updatePrinters(list);
            root.fetchAllJobs();
            root.cupsStateUpdate();
        });
    }

    function updatePrinters(printersData) {
        printerNames = printersData.map(p => p.name);

        let printersObj = {};
        for (var i = 0; i < printersData.length; i++) {
            let printer = printersData[i];
            printersObj[printer.name] = {
                "name": printer.name,
                "uri": printer.uri || "",
                "state": printer.state,
                "stateReason": printer.stateReason,
                "location": printer.location || "",
                "info": printer.info || "",
                "makeModel": printer.makeModel || "",
                "accepting": printer.accepting !== false,
                "jobs": []
            };
        }
        printers = printersObj;

        if (printerNames.length > 0) {
            if (selectedPrinter.length > 0) {
                if (!printerNames.includes(selectedPrinter)) {
                    selectedPrinter = printerNames[0];
                }
            } else {
                selectedPrinter = printerNames[0];
            }
        }
    }

    function fetchAllJobs() {
        for (var i = 0; i < printerNames.length; i++) {
            fetchJobsForPrinter(printerNames[i]);
        }
    }

    function getSelectedPrinter() {
        return selectedPrinter;
    }

    function setSelectedPrinter(printerName) {
        if (printerNames.length > 0) {
            if (printerNames.includes(printerName)) {
                selectedPrinter = printerName;
            } else {
                selectedPrinter = printerNames[0];
            }
        }
    }

    function getPrintersNum() {
        if (!cupsAvailable)
            return 0;

        return printerNames.length;
    }

    function getPrintersNames() {
        if (!cupsAvailable)
            return [];

        return printerNames;
    }

    function getTotalJobsNum() {
        if (!cupsAvailable)
            return 0;

        var result = 0;
        for (var i = 0; i < printerNames.length; i++) {
            var printerName = printerNames[i];
            if (printers[printerName] && printers[printerName].jobs) {
                result += printers[printerName].jobs.length;
            }
        }
        return result;
    }

    function getCurrentPrinterState() {
        if (!cupsAvailable || !selectedPrinter)
            return "";

        var printer = printers[selectedPrinter];
        return printer.state;
    }

    function getCurrentPrinterStatePrettyShort() {
        if (!cupsAvailable || !selectedPrinter)
            return "";

        var printer = printers[selectedPrinter];
        return getPrinterStateTranslation(printer.state) + " (" + getPrinterStateReasonTranslation(printer.stateReason) + ")";
    }

    function getCurrentPrinterJobs() {
        if (!cupsAvailable || !selectedPrinter)
            return [];

        return getJobs(selectedPrinter);
    }

    function getJobs(printerName) {
        if (!cupsAvailable)
            return "";

        var printer = printers[printerName];
        return printer.jobs;
    }

    // `lpstat -l -o NAME`: "NAME-ID user size date" then indented Status/Alerts lines.
    function parseJobs(output, printerName) {
        const jobs = [];
        let cur = null;
        for (const line of output.split("\n")) {
            const m = /^(\S+)-(\d+)\s+(\S+)\s+(\d+)\s+(.*)$/.exec(line);
            if (m && m[1] === printerName) {
                const when = Date.parse(m[5].trim());
                cur = {
                    "id": Number(m[2]),
                    "user": m[3],
                    "size": Number(m[4]) || 0,
                    "timeCreated": isNaN(when) ? Date.now() : when,
                    "state": "pending"
                };
                jobs.push(cur);
            } else if (cur && /^\s+Alerts:/.test(line)) {
                if (line.includes("job-hold-until-specified"))
                    cur.state = "pending-held";
                else if (line.includes("job-printing"))
                    cur.state = "processing";
            }
        }
        return jobs;
    }

    function fetchJobsForPrinter(printerName) {
        _cups(["lpstat", "-l", "-o", printerName], (output, ok) => {
            if (!printers[printerName])
                return;
            const updatedPrinters = Object.assign({}, printers);
            updatedPrinters[printerName] = Object.assign({}, updatedPrinters[printerName], {
                "jobs": ok ? root.parseJobs(output, printerName) : []
            });
            printers = updatedPrinters;
        });
    }

    function pausePrinter(printerName) {
        if (cupsAvailable)
            _action(["cupsdisable", printerName], I18n.tr("Failed to pause printer"), getState);
    }

    function resumePrinter(printerName) {
        if (cupsAvailable)
            _action(["cupsenable", printerName], I18n.tr("Failed to resume printer"), getState);
    }

    function cancelJob(printerName, jobID) {
        if (cupsAvailable)
            _action(["cancel", String(jobID)], I18n.tr("Failed to cancel selected job"), () => fetchJobsForPrinter(printerName));
    }

    function purgeJobs(printerName) {
        if (cupsAvailable)
            _action(["cancel", "-a", printerName], I18n.tr("Failed to cancel all jobs"), () => fetchJobsForPrinter(printerName));
    }

    // `lpinfo -l -v`: "Device: uri = ..." blocks with class, info, make-and-model, location.
    function getDevices() {
        if (!cupsAvailable)
            return;
        loadingDevices = true;
        _cups(["lpinfo", "-l", "-v"], (output, ok) => {
            loadingDevices = false;
            if (!ok) {
                log.warn("lpinfo -v failed:", output.trim());
                return;
            }
            const list = [];
            let cur = null;
            const keys = {
                "class": "class",
                "info": "info",
                "make-and-model": "makeModel",
                "device-id": "deviceId",
                "location": "location"
            };
            for (const line of output.split("\n")) {
                let m = /^Device:\s*uri\s*=\s*(.*)$/.exec(line);
                if (m) {
                    cur = {
                        "uri": m[1].trim()
                    };
                    list.push(cur);
                    continue;
                }
                m = /^\s+([a-z-]+)\s*=\s*(.*)$/.exec(line);
                if (cur && m && keys[m[1]])
                    cur[keys[m[1]]] = m[2].trim();
            }
            devices = list;
        }, 60000);
    }

    // `lpinfo -m`: "NAME MAKE-AND-MODEL" per driver.
    function getPPDs() {
        if (!cupsAvailable)
            return;
        loadingPPDs = true;
        _cups(["lpinfo", "-m"], (output, ok) => {
            loadingPPDs = false;
            if (!ok)
                return;
            ppds = output.split("\n").filter(l => l.trim()).map(l => {
                const i = l.indexOf(" ");
                return i < 0 ? {
                    "name": l,
                    "makeModel": l
                } : {
                    "name": l.substring(0, i),
                    "makeModel": l.substring(i + 1).trim()
                };
            });
        }, 60000);
    }

    // `lpstat -c`: "members of class NAME:" then one member per indented line.
    function getClasses() {
        if (!cupsAvailable)
            return;
        loadingClasses = true;
        _cups(["lpstat", "-c"], (output, ok) => {
            loadingClasses = false;
            const list = [];
            let cur = null;
            for (const line of (ok ? output : "").split("\n")) {
                const m = /^members of class (\S+):/.exec(line);
                if (m) {
                    cur = {
                        "name": m[1],
                        "members": []
                    };
                    list.push(cur);
                } else if (cur && /^\s+\S/.test(line)) {
                    cur.members.push(line.trim());
                }
            }
            printerClasses = list;
        });
    }

    // Whether something answers at host:port; for IPP, what it says it is (ipptool).
    function testConnection(host, port, protocol, callback) {
        if (!cupsAvailable)
            return;
        const proto = protocol || "ipp";
        const uri = proto === "socket" ? "socket://" + host + ":" + port : proto === "lpd" ? "lpd://" + host + "/queue" : proto + "://" + host + ":" + port + "/ipp/print";
        const script = 'timeout 5 bash -c "exec 3<>/dev/tcp/$1/$2" 2>/dev/null || { echo unreachable; exit 0; }; echo reachable;' + ' case $3 in ipp*) ipptool -T 5 -tv "$4" get-printer-attributes.test 2>/dev/null | grep -E "printer-(make-and-model|info|name) " ;; esac; exit 0';
        Proc.runCommand(null, ["sh", "-c", script, "cups", host, String(port), proto, uri], (output, exitCode) => {
            const lines = (output || "").split("\n");
            const reachable = lines[0] === "reachable";
            const attr = name => {
                const l = lines.find(x => x.includes(name + " "));
                return l ? l.split("=").slice(1).join("=").trim() : "";
            };
            if (callback)
                callback({
                    "result": {
                        "reachable": reachable,
                        "uri": reachable ? uri : "",
                        "makeModel": attr("printer-make-and-model"),
                        "info": attr("printer-info"),
                        "name": attr("printer-name"),
                        "error": reachable ? "" : I18n.tr("No printer answered there")
                    }
                });
        }, 0, 15000);
    }

    function createPrinter(name, deviceURI, ppd, options) {
        if (!cupsAvailable)
            return;
        creatingPrinter = true;
        const argv = ["lpadmin", "-p", name, "-E", "-v", deviceURI, "-m", ppd];
        if (options?.location)
            argv.push("-L", options.location);
        if (options?.information)
            argv.push("-D", options.information);
        if (options?.shared !== undefined)
            argv.push("-o", "printer-is-shared=" + (options.shared ? "true" : "false"));
        if (options?.errorPolicy)
            argv.push("-o", "printer-error-policy=" + options.errorPolicy);
        _cups(argv, (output, ok) => {
            creatingPrinter = false;
            if (!ok) {
                ToastService.showError(I18n.tr("Failed to create printer"), output.trim().split("\n").pop() || "");
                return;
            }
            ToastService.showInfo(I18n.tr("Printer created successfully"));
            getState();
        }, 60000);
    }

    function deletePrinter(printerName) {
        if (!cupsAvailable)
            return;
        _action(["lpadmin", "-x", printerName], I18n.tr("Failed to delete printer"), () => {
            if (selectedPrinter === printerName)
                selectedPrinter = "";
            getState();
        }, I18n.tr("Printer deleted"));
    }

    function acceptJobs(printerName) {
        if (cupsAvailable)
            _action(["cupsaccept", printerName], I18n.tr("Failed to enable job acceptance"), getState);
    }

    function rejectJobs(printerName) {
        if (cupsAvailable)
            _action(["cupsreject", printerName], I18n.tr("Failed to disable job acceptance"), getState);
    }

    function printTestPage(printerName) {
        if (!cupsAvailable)
            return;
        _action(["lp", "-d", printerName, "-t", "Test page", "/usr/share/cups/data/testprint"], I18n.tr("Failed to print test page"), () => fetchJobsForPrinter(printerName), I18n.tr("Test page sent to printer"));
    }

    function restartJob(jobID) {
        if (cupsAvailable)
            _action(["lp", "-i", String(jobID), "-H", "restart"], I18n.tr("Failed to restart job"), fetchAllJobs);
    }

    function holdJob(jobID, holdUntil) {
        if (cupsAvailable)
            _action(["lp", "-i", String(jobID), "-H", holdUntil || "indefinite"], I18n.tr("Failed to hold job"), fetchAllJobs);
    }

    function deleteClass(className) {
        if (cupsAvailable)
            _action(["lpadmin", "-x", className], I18n.tr("Failed to delete class"), getClasses);
    }

    function getPrinterData(printerName) {
        if (!printers || !printers[printerName])
            return null;
        return printers[printerName];
    }

    function getJobStateTranslation(state) {
        switch (state) {
        case "pending":
            return I18n.tr("Pending", "printer job state");
        case "pending-held":
            return I18n.tr("Held", "printer job state, job is on hold");
        case "processing":
            return I18n.tr("Processing", "printer job state, also printer state");
        case "processing-stopped":
            return I18n.tr("Stopped", "printer job state, also printer state");
        case "canceled":
            return I18n.tr("Canceled", "printer job state");
        case "aborted":
            return I18n.tr("Aborted", "printer job state");
        case "completed":
            return I18n.tr("Completed", "printer job state");
        default:
            return state;
        }
    }

    readonly property var states: ({
            "idle": I18n.tr("Idle", "adjective, printer state", true),
            "processing": I18n.tr("Processing"),
            "stopped": I18n.tr("Stopped")
        })

    readonly property var reasonsGeneral: ({
            "none": I18n.tr("None"),
            "other": I18n.tr("Other", "printer state reason")
        })

    readonly property var reasonsSupplies: ({
            "toner-low": I18n.tr("Toner Low"),
            "toner-empty": I18n.tr("Toner Empty"),
            "marker-supply-low": I18n.tr("Marker Supply Low"),
            "marker-supply-empty": I18n.tr("Marker Supply Empty"),
            "marker-waste-almost-full": I18n.tr("Marker Waste Almost Full"),
            "marker-waste-full": I18n.tr("Marker Waste Full")
        })

    readonly property var reasonsMedia: ({
            "media-low": I18n.tr("Media Low"),
            "media-empty": I18n.tr("Media Empty"),
            "media-needed": I18n.tr("Media Needed"),
            "media-jam": I18n.tr("Media Jam")
        })

    readonly property var reasonsParts: ({
            "cover-open": I18n.tr("Cover Open"),
            "door-open": I18n.tr("Door Open"),
            "interlock-open": I18n.tr("Interlock Open"),
            "output-tray-missing": I18n.tr("Output Tray Missing"),
            "output-area-almost-full": I18n.tr("Output Area Almost Full"),
            "output-area-full": I18n.tr("Output Area Full")
        })

    readonly property var reasonsErrors: ({
            "paused": I18n.tr("Paused", "printer state reason"),
            "shutdown": I18n.tr("Shutdown", "printer state reason, the printer has shut down"),
            "connecting-to-device": I18n.tr("Connecting to Device"),
            "timed-out": I18n.tr("Timed Out"),
            "stopping": I18n.tr("Stopping", "printer state reason"),
            "stopped-partly": I18n.tr("Stopped Partly")
        })

    readonly property var reasonsService: ({
            "spool-area-full": I18n.tr("Spool Area Full"),
            "cups-missing-filter-warning": I18n.tr("CUPS Missing Filter Warning"),
            "cups-insecure-filter-warning": I18n.tr("CUPS Insecure Filter Warning")
        })

    readonly property var reasonsConnectivity: ({
            "offline-report": I18n.tr("Offline Report"),
            "moving-to-paused": I18n.tr("Moving to Paused")
        })

    readonly property var severitySuffixes: ({
            "-error": I18n.tr("Error"),
            "-warning": I18n.tr("Warning", "noun, printer state reason severity"),
            "-report": I18n.tr("Report", "noun, printer state reason severity")
        })

    function getPrinterStateTranslation(state) {
        return states[state] || state;
    }

    function getPrinterStateReasonTranslation(reason) {
        let allReasons = Object.assign({}, reasonsGeneral, reasonsSupplies, reasonsMedia, reasonsParts, reasonsErrors, reasonsService, reasonsConnectivity);

        let basReason = reason;
        let suffix = "";

        for (let s in severitySuffixes) {
            if (reason.endsWith(s)) {
                basReason = reason.slice(0, -s.length);
                suffix = severitySuffixes[s];
                break;
            }
        }

        let translation = allReasons[basReason] || basReason;
        return suffix ? translation + " (" + suffix + ")" : translation;
    }
}
