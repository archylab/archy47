// Adding a printer (inside Printers.qml): pick one found nearby, or give its address and
// test it; the driver is suggested (driverless/IPP Everywhere when the printer speaks it);
// name it and add. CupsService (filteredDevices, getDevices, loadingDevices, ppds, getPPDs,
// loadingPPDs, getMatchingPPDs, getDeviceDisplayName, getDeviceSubtitle,
// suggestPrinterName, decodeUri, testConnection, createPrinter, creatingPrinter).
import QtQuick
import qs.Services
import ".."

Column {
    id: pa
    property var ui: null
    signal done()

    width: parent ? parent.width : 400

    property string mode: "nearby"          // or "address"
    property var device: null
    property string host: ""
    property string port: "631"
    property string protocol: "ipp"
    property bool testing: false
    property var test: null                // { ok, text, uri, model }
    property string ppd: ""
    property var suggested: []
    property bool pickDriver: false
    property string driverQuery: ""

    readonly property string uri: device ? device.uri
        : mode === "address" && test && test.ok ? (test.uri || protocol + "://" + host + ":" + (parseInt(port) || 631) + (protocol.startsWith("ipp") ? "/ipp/print" : ""))
        : ""
    readonly property var ppdItem: CupsService.ppds.find(p => p.name === ppd) || null
    readonly property var driverMatches: {
        const q = driverQuery.trim().toLowerCase();
        const rest = CupsService.ppds.filter(p => !suggested.some(s => s.name === p.name));
        return suggested.concat(rest).filter(p => !q || (p.makeModel || p.name).toLowerCase().includes(q)).slice(0, 30);
    }

    Component.onCompleted: {
        if (CupsService.devices.length === 0)
            CupsService.getDevices();
        if (CupsService.ppds.length === 0)
            CupsService.getPPDs();
    }
    Connections {
        target: CupsService
        function onPpdsChanged() { pa.suggest(); }
    }

    function cleanName(s) { return String(s || "").replace(/[^a-zA-Z0-9_-]/g, "-").replace(/-+/g, "-").replace(/^-|-$/g, "").substring(0, 32) || "Printer"; }
    function choose(d) {
        device = d;
        if (!nameBox.text)
            nameBox.text = CupsService.suggestPrinterName(d);
        if (d.location && !placeBox.text)
            placeBox.text = CupsService.decodeUri(d.location);
        ppd = "";
        suggest();
    }
    function suggest() {
        let s = [];
        if (device) {
            s = CupsService.getMatchingPPDs(device);
        } else if (test && test.ok) {
            const model = String(test.model || "").toLowerCase().replace(/[^a-z0-9]/g, "");
            if (model)
                s = CupsService.ppds.filter(p => {
                    const n = String(p.makeModel || "").toLowerCase().replace(/[^a-z0-9]/g, "");
                    return n && (n.includes(model) || model.includes(n));
                });
            for (const d of CupsService.ppds.filter(p => p.name === "driverless" || p.name === "everywhere"))
                if (!s.some(x => x.name === d.name))
                    s.push(d);
        }
        suggested = s;
        if (!ppd && s.length)
            ppd = s[0].name;
    }
    function runTest() {
        testing = true;
        test = null;
        CupsService.testConnection(host.trim(), parseInt(port) || 631, protocol, response => {
            pa.testing = false;
            if (response.error) {
                pa.test = { ok: false, text: String(response.error) };
                return;
            }
            const r = response.result || {};
            pa.test = { ok: r.reachable === true, text: r.reachable ? (r.makeModel || r.info || "Found it") : (r.error || "No printer answered there"),
                         uri: r.uri || "", model: r.makeModel || "" };
            if (r.reachable && r.name && !nameBox.text)
                nameBox.text = pa.cleanName(r.name);
            pa.suggest();
        });
    }

    Option {
        ui: pa.ui; indent: 54; label: "Find it"
        Segments {
            ui: pa.ui
            options: [["nearby", "Nearby"], ["address", "By address"]]
            value: pa.mode
            onChosen: v => { pa.mode = v; pa.device = null; pa.test = null; pa.ppd = ""; pa.suggested = []; }
        }
    }

    // Nearby.
    Repeater {
        model: pa.mode === "nearby" ? CupsService.filteredDevices : []
        Line {
            required property var modelData
            ui: pa.ui
            icon: pa.device && pa.device.uri === modelData.uri ? "radio_button_checked" : "radio_button_unchecked"
            title: CupsService.getDeviceDisplayName(modelData)
            detail: CupsService.getDeviceSubtitle(modelData)
            active: !!pa.device && pa.device.uri === modelData.uri
            onClicked: pa.choose(modelData)
        }
    }
    Line {
        visible: pa.mode === "nearby"
        ui: pa.ui
        icon: "refresh"
        busy: CupsService.loadingDevices
        title: CupsService.loadingDevices ? "Looking for printers…" : CupsService.filteredDevices.length ? "Look again" : "None found: look again"
        detail: CupsService.loadingDevices ? "" : "Turn the printer on and join it to this network"
        onClicked: if (!CupsService.loadingDevices) CupsService.getDevices()
    }

    // By address.
    Option {
        visible: pa.mode === "address"
        ui: pa.ui; indent: 54; label: "Address"
        Row {
            spacing: 6
            Field { ui: pa.ui; width: 170; mono: true; placeholder: "192.168.1.20"; text: pa.host
                    onEdited: t => { pa.host = t; pa.test = null; } }
            Field { ui: pa.ui; width: 64; mono: true; placeholder: "631"; text: pa.port
                    onEdited: t => { pa.port = t; pa.test = null; } }
        }
    }
    Option {
        visible: pa.mode === "address"
        ui: pa.ui; indent: 54; label: "Protocol"
        Segments {
            ui: pa.ui
            options: [["ipp", "IPP"], ["ipps", "IPPS"], ["lpd", "LPD"], ["socket", "Socket"]]
            value: pa.protocol
            onChosen: v => { pa.protocol = v; pa.test = null; }
        }
    }
    Option {
        visible: pa.mode === "address"
        ui: pa.ui; indent: 54
        label: pa.testing ? "Testing…" : !pa.test ? "Check that it answers" : pa.test.ok ? "Found it" : "No answer"
        detail: pa.test ? pa.test.text : ""
        Pill { ui: pa.ui; label: "Test"; enabled: pa.host.trim() !== "" && !pa.testing; onClicked: pa.runTest() }
    }

    // Driver, name, place.
    Option {
        visible: pa.uri !== ""
        ui: pa.ui; indent: 54
        label: "Driver"
        detail: CupsService.loadingPPDs ? "Loading drivers…"
              : pa.ppdItem ? (pa.suggested.some(s => s.name === pa.ppd) ? "Suggested: " : "") + (pa.ppdItem.makeModel || pa.ppdItem.name)
              : "None chosen"
        Pill { ui: pa.ui; label: pa.pickDriver ? "Done" : "Change"; onClicked: { pa.pickDriver = !pa.pickDriver; pa.driverQuery = ""; } }
    }
    Item {
        visible: pa.uri !== "" && pa.pickDriver
        width: pa.width
        height: 46
        Field {
            x: 54
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(320, parent.width - 72)
            ui: pa.ui
            placeholder: "Search drivers"
            onEdited: t => pa.driverQuery = t
        }
    }
    Repeater {
        model: pa.uri !== "" && pa.pickDriver ? pa.driverMatches : []
        Line {
            required property var modelData
            ui: pa.ui
            height: 44
            icon: modelData.name === pa.ppd ? "radio_button_checked" : "radio_button_unchecked"
            title: modelData.makeModel || modelData.name
            detail: pa.suggested.some(s => s.name === modelData.name) ? "Suggested" : ""
            active: modelData.name === pa.ppd
            onClicked: { pa.ppd = modelData.name; pa.pickDriver = false; }
        }
    }
    Option {
        visible: pa.uri !== ""
        ui: pa.ui; indent: 54; label: "Name"
        Field { id: nameBox; ui: pa.ui; width: 220; placeholder: "No spaces"; onEdited: t => text = t.replace(/\s/g, "-") }
    }
    Option {
        visible: pa.uri !== ""
        ui: pa.ui; indent: 54; label: "Where it is"
        Field { id: placeBox; ui: pa.ui; width: 220; placeholder: "Optional, e.g. Study" }
    }
    Item {
        width: pa.width
        height: 52
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Pill { ui: pa.ui; label: "Cancel"; onClicked: pa.done() }
            Pill {
                ui: pa.ui
                primary: true
                label: CupsService.creatingPrinter ? "Adding…" : "Add printer"
                enabled: pa.uri !== "" && pa.ppd !== "" && nameBox.text !== "" && !CupsService.creatingPrinter
                onClicked: {
                    CupsService.createPrinter(nameBox.text, pa.uri, pa.ppd, { location: placeBox.text, information: "" });
                    pa.done();
                }
            }
        }
    }
}
