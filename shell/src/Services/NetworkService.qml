pragma Singleton
pragma ComponentBehavior: Bound

// Wi-Fi, Ethernet, mobile data, hotspot and VPN, straight from NetworkManager through
// nmcli (no dms daemon). `nmcli monitor` says when something changed; one sh run of
// NetworkManager.js's STATE_SCRIPT then reads the whole state, parsed into the same
// shapes the dms backend used to send (wifiNetworks, savedWifiNetworks, wifiDevices,
// ethernetDevices, wiredConnections, cellularDevices, vpnProfiles, vpnActive...).
//
// NetworkManager has no secret agent here: when an activation needs a password nmcli
// fails with "Secrets were required", and credentialsNeeded() asks for it through the
// password dialog (WifiPasswordDialog). The answer is saved into the profile (or handed
// to nmcli once in a passwd-file when it shouldn't be remembered).
//
// Secrets never go on a long-running command line: they reach sh in the environment
// (NM_SECRET) and only the short `nmcli connection add|modify` that stores them sees
// them as an argument.

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import "NetworkManager.js" as NM

Singleton {
    id: root
    readonly property var log: Log.scoped("NetworkService")

    // ── State ─────────────────────────────────────────────────────────────────────
    property bool networkAvailable: false
    property string backend: ""
    property string networkStatus: "disconnected"
    property string primaryConnection: ""

    property string ethernetIP: ""
    property string ethernetInterface: ""
    property bool ethernetConnected: false
    property string ethernetConnectionUuid: ""
    property var ethernetDevices: []
    property var wiredConnections: []

    property string cellularIP: ""
    property string cellularInterface: ""
    property bool cellularConnected: false
    property bool cellularEnabled: true
    property bool cellularHardwareEnabled: true
    property string cellularConnectionUuid: ""
    property var cellularDevices: []
    property var cellularConnections: []
    readonly property var activeCellularDevice: {
        const devices = cellularDevices || [];
        return devices.find(d => d.connected) || (devices.length > 0 ? devices[0] : null);
    }
    // nmcli doesn't report a modem's signal or access technology (ModemManager does).
    readonly property int cellularSignalStrength: activeCellularDevice?.signalQuality ?? 0
    readonly property string cellularAccessTech: activeCellularDevice?.accessTech ?? ""
    readonly property bool cellularAvailable: (cellularDevices?.length ?? 0) > 0
    readonly property string cellularSignalIcon: {
        if (!cellularAvailable || !cellularEnabled || !cellularHardwareEnabled)
            return "signal_cellular_off";
        if (activeCellularDevice.signalQuality === undefined)
            return "network_cell";
        if (cellularSignalStrength >= 80)
            return "signal_cellular_4_bar";
        if (cellularSignalStrength >= 60)
            return "signal_cellular_3_bar";
        if (cellularSignalStrength >= 40)
            return "signal_cellular_2_bar";
        if (cellularSignalStrength >= 20)
            return "signal_cellular_1_bar";
        return "signal_cellular_0_bar";
    }

    property string wifiIP: ""
    property string wifiInterface: ""
    property bool wifiConnected: false
    property bool wifiEnabled: true
    property string wifiConnectionUuid: ""
    property string wifiDevicePath: ""
    property string activeAccessPointPath: ""
    property var wifiDevices: []
    readonly property string wifiDeviceOverride: SessionData.wifiDeviceOverride || ""
    property string connectingDevice: ""
    readonly property string effectiveWifiDevice: {
        if (!wifiDeviceOverride)
            return "";
        return wifiDevices.some(d => d.name === wifiDeviceOverride) ? wifiDeviceOverride : "";
    }

    property string currentWifiSSID: ""
    property int wifiSignalStrength: 0
    property var wifiNetworks: []
    property var savedConnections: []
    property var savedWifiNetworks: []
    property var ssidToConnectionName: ({})
    readonly property string wifiSignalIcon: {
        if (isConnecting)
            return "wifi";
        if (!wifiConnected)
            return "wifi_off";
        if (wifiSignalStrength >= 50)
            return "wifi";
        if (wifiSignalStrength >= 25)
            return "wifi_2_bar";
        return "wifi_1_bar";
    }

    readonly property string userPreference: SettingsData.networkPreference
    property bool isConnecting: false
    readonly property bool isWifiConnecting: isConnecting && !ethernetConnected && !wifiToggling
    property string connectingSSID: ""
    property string connectionError: ""

    property bool isScanning: false
    property bool autoScan: false

    readonly property bool wifiAvailable: !stateInitialized || wifiDevices.length > 0
    property bool wifiToggling: false
    property bool cellularToggling: false
    property bool changingPreference: false
    property string targetPreference: ""
    readonly property int savedWifiStateApiVersion: 26
    readonly property int hotspotApiVersion: 28

    property bool hotspotSupported: false
    property bool hotspotAvailable: false
    property bool hotspotConfigured: false
    property bool hotspotEnabled: false
    property bool hotspotActivating: false
    property bool hotspotSecured: false
    property string hotspotSSID: ""
    property string hotspotDevice: ""
    property string hotspotBand: ""
    property string hotspotUuid: ""
    readonly property bool hotspotWouldDisconnectWifi: hotspotSupported && !hotspotEnabled && !hotspotActivating && hotspotTargetWouldDisconnectWifi(hotspotDevice, hotspotBand)
    property bool hotspotBusy: false
    property string hotspotError: ""

    property string connectionStatus: ""
    property string lastConnectionError: ""
    property bool passwordDialogShouldReopen: false
    property bool autoRefreshEnabled: false
    property string wifiPassword: ""
    property string forgetSSID: ""

    property string networkInfoSSID: ""
    property string networkInfoDetails: ""
    property bool networkInfoLoading: false
    property string networkWiredInfoUUID: ""
    property string networkWiredInfoDetails: ""
    property bool networkWiredInfoLoading: false

    property int refCount: 0
    property bool stateInitialized: false
    readonly property bool subscriptionConnected: monitor.running

    // ── VPN ───────────────────────────────────────────────────────────────────────
    property var vpnProfiles: []
    property var vpnActive: []
    property bool vpnAvailable: false
    property bool vpnIsBusy: false
    property string lastConnectedVpnUuid: SessionData.vpnLastConnected || ""
    property string pendingVpnUuid: ""
    property string vpnError: ""
    property string vpnErrorUuid: ""
    readonly property var profiles: {
        const merged = vpnProfiles ? vpnProfiles.slice() : [];
        const seen = new Set(merged.map(p => p.uuid));
        for (const active of vpnActive || []) {
            if (seen.has(active.uuid))
                continue;
            merged.unshift({
                uuid: active.uuid, name: active.name || "Active VPN", serviceType: active.serviceType || "", type: active.type || "",
                state: active.state || "", device: active.device || "", transient: true, canDelete: false, canExpand: false
            });
        }
        return merged;
    }
    readonly property var activeUuids: vpnActive.map(v => v.uuid).filter(u => !!u)
    readonly property var activeNames: vpnActive.map(v => v.name).filter(n => !!n)
    readonly property string activeUuid: activeUuids.length > 0 ? activeUuids[0] : ""
    readonly property string activeName: activeNames.length > 0 ? activeNames[0] : ""
    readonly property string activeState: vpnActive.length > 0 ? (vpnActive[0].state || "") : ""
    readonly property bool vpnConnected: activeUuids.length > 0
    readonly property string vpnActiveUuid: activeUuid
    readonly property string vpnActiveName: activeName

    // ── Secret prompts ────────────────────────────────────────────────────────────
    property string credentialsToken: ""
    property string credentialsSSID: ""
    property string credentialsSetting: ""
    property var credentialsFields: []
    property var credentialsHints: []
    property string credentialsReason: ""
    property bool credentialsRequested: false
    property var _prompts: ({})
    property int _promptCounter: 0

    // QR codes for networks need qrencode.
    property bool qrAvailable: false

    signal networksUpdated
    signal connectionChanged
    signal credentialsNeeded(string token, string ssid, string setting, var fields, var hints, string reason, string connType, string connName, string vpnService, var fieldsInfo)

    property var _state: null
    property bool _refreshing: false
    property bool _refreshAgain: false

    Component.onCompleted: {
        refresh();
        run("command -v qrencode >/dev/null", [], (out, code) => root.qrAvailable = code === 0);
    }

    // ── Running nmcli ─────────────────────────────────────────────────────────────
    // Arguments "@SECRET@" (or containing it) get NM_SECRET from the environment.
    readonly property string _subst: 'exec 2>&1; for a; do shift; case $a in *@SECRET@*) a="${a%%@SECRET@*}$NM_SECRET${a#*@SECRET@}";; esac; set -- "$@" "$a"; done; '
    readonly property string _scriptNm: _subst + 'exec nmcli "$@"'
    readonly property string _scriptUp: 'exec 2>&1; exec nmcli --wait 90 connection up "$@"'
    readonly property string _scriptAddUp: _subst + 'out=$(nmcli connection add "$@") || { echo "$out"; exit 2; }; '
        + 'uuid=$(printf "%s" "$out" | sed -n "s/.*(\\([0-9a-f-]\\{36\\}\\)) successfully added.*/\\1/p"); echo "ADDED $uuid"; '
        + 'nmcli --wait 90 connection up "$uuid" && exit 0; rc=$?; '
        + '[ -n "$NM_DELETE_ON_FAIL" ] && nmcli connection delete "$uuid" >/dev/null 2>&1; exit $rc'
    readonly property string _scriptModUp: _subst + 'uuid=$1; shift; nmcli connection modify "$uuid" "$@" || exit 2; exec nmcli --wait 90 connection up "$uuid"'
    readonly property string _scriptUpSecrets: 'exec 2>&1; umask 077; f=$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/archelon-nm.XXXXXX") || exit 1; '
        + 'printf "%s\\n" "$NM_SECRET" > "$f"; nmcli --wait 90 connection up "$1" passwd-file "$f"; rc=$?; rm -f "$f"; exit $rc'

    Component {
        id: procComp
        Process {
            stdout: StdioCollector {}
        }
    }

    // Run an sh script with args; callback(output with stderr, exit code).
    function run(script, args, callback, env) {
        const p = procComp.createObject(root, {
            command: ["sh", "-c", script, "sh"].concat(args || []),
            environment: env || {}
        });
        let out = null, code = null, done = false;
        const finish = () => {
            if (done || out === null || code === null)
                return;
            done = true;
            try {
                if (callback)
                    callback(out, code);
            } catch (e) {
                log.warn("nmcli callback failed:", e);
            }
            p.destroy();
        };
        p.stdout.streamFinished.connect(() => {
            out = p.stdout.text || "";
            finish();
        });
        p.exited.connect(c => {
            code = c;
            finish();
        });
        p.running = true;
    }
    function nmcli(args, callback, env) {
        run(_scriptNm, args, callback, env);
    }

    // ── Live updates ──────────────────────────────────────────────────────────────
    Process {
        id: monitor
        command: ["nmcli", "monitor"]
        running: true
        stdout: SplitParser {
            onRead: _ => debounce.restart()
        }
        onExited: monitorRetry.start()
    }
    Timer {
        id: monitorRetry
        interval: 10000
        onTriggered: monitor.running = true
    }
    Timer {
        id: debounce
        interval: 300
        onTriggered: root.refresh()
    }
    // Signal strength and new access points don't show up in `nmcli monitor`.
    Timer {
        interval: root.refCount > 0 ? 10000 : 30000
        repeat: true
        running: root.networkAvailable
        onTriggered: {
            if (root.autoScan && root.wifiEnabled)
                root.scanWifi();
            else
                root.refresh();
        }
    }
    Timer {
        id: scanSettle
        interval: 3500
        onTriggered: root.refresh(() => root.isScanning = false)
    }

    function refresh(after) {
        if (_refreshing) {
            _refreshAgain = true;
            if (after)
                Qt.callLater(after);
            return;
        }
        _refreshing = true;
        run(NM.STATE_SCRIPT, [], (out, code) => {
            _refreshing = false;
            if (code === 3) {
                if (networkAvailable)
                    log.info("NetworkManager isn't running");
                networkAvailable = false;
                vpnAvailable = false;
                backend = "";
            } else {
                networkAvailable = true;
                vpnAvailable = true;
                updateState(NM.parseState(out));
                stateInitialized = true;
            }
            if (after)
                after();
            if (_refreshAgain) {
                _refreshAgain = false;
                refresh();
            }
        });
    }

    function keepUnchanged(previous, next) {
        if (!(previous instanceof Array) || !(next instanceof Array))
            return next;
        const byContent = new Map();
        for (const item of previous)
            byContent.set(JSON.stringify(item), item);
        let same = previous.length === next.length;
        const merged = [];
        for (let i = 0; i < next.length; i++) {
            const item = byContent.get(JSON.stringify(next[i])) ?? next[i];
            same = same && item === previous[i];
            merged.push(item);
        }
        return same ? previous : merged;
    }

    function updateState(st) {
        _state = st;
        backend = st.backend;
        networkStatus = st.networkStatus;
        primaryConnection = st.primaryConnection || "";

        ethernetIP = st.ethernetIP || "";
        ethernetInterface = st.ethernetDevice || "";
        ethernetConnected = st.ethernetConnected;
        ethernetConnectionUuid = st.ethernetConnectionUuid || "";
        ethernetDevices = keepUnchanged(ethernetDevices, st.ethernetDevices);
        wiredConnections = keepUnchanged(wiredConnections, st.wiredConnections);

        cellularIP = st.cellularIP || "";
        cellularInterface = st.cellularDevice || "";
        cellularConnected = st.cellularConnected;
        cellularEnabled = st.cellularEnabled;
        cellularHardwareEnabled = st.cellularHardwareEnabled;
        cellularConnectionUuid = st.cellularConnectionUuid || "";
        cellularDevices = keepUnchanged(cellularDevices, st.cellularDevices);
        cellularConnections = keepUnchanged(cellularConnections, st.cellularConnections);

        wifiIP = st.wifiIP || "";
        wifiInterface = st.wifiDevice || "";
        wifiConnected = !!st.wifiConnected;
        wifiEnabled = st.wifiEnabled;
        wifiConnectionUuid = st.wifiConnectionUuid || "";
        wifiDevices = keepUnchanged(wifiDevices, st.wifiDevices);
        const activating = st.wifiDevices.find(d => d.state === "activating");
        connectingDevice = activating ? activating.name : "";
        currentWifiSSID = st.wifiSSID || "";
        wifiSignalStrength = st.wifiSignal || 0;

        wifiNetworks = keepUnchanged(wifiNetworks, st.wifiNetworks);
        const saved = keepUnchanged(savedWifiNetworks, st.savedWifiNetworks);
        if (saved !== savedWifiNetworks) {
            const mapping = {};
            for (const n of saved)
                mapping[n.ssid] = n.ssid;
            savedWifiNetworks = saved;
            savedConnections = saved;
            ssidToConnectionName = mapping;
        }

        const wasActivating = hotspotActivating;
        const wasEnabled = hotspotEnabled;
        hotspotSupported = st.hotspotSupported;
        hotspotAvailable = st.hotspotAvailable;
        hotspotConfigured = st.hotspotConfigured;
        hotspotEnabled = st.hotspotEnabled;
        hotspotActivating = st.hotspotActivating;
        hotspotSecured = st.hotspotSecured;
        hotspotSSID = st.hotspotSSID;
        hotspotDevice = st.hotspotDevice;
        hotspotBand = st.hotspotBand;
        hotspotUuid = st.hotspotUuid;
        if ((wasActivating || hotspotBusy) && !wasEnabled && hotspotEnabled)
            ToastService.showInfo(I18n.tr("Hotspot started", "hotspot start success message"));

        vpnProfiles = keepUnchanged(vpnProfiles, st.vpnProfiles);
        vpnActive = keepUnchanged(vpnActive, st.vpnActive);
        if (vpnConnected && activeUuid && activeState === "activated" && activeUuid !== lastConnectedVpnUuid) {
            lastConnectedVpnUuid = activeUuid;
            SessionData.setVpnLastConnected(activeUuid);
        }

        networksUpdated();
        connectionChanged();
    }

    // ── Refs and scanning ─────────────────────────────────────────────────────────
    function addRef() {
        refCount++;
        if (refCount === 1)
            startAutoScan();
    }
    function removeRef() {
        refCount = Math.max(0, refCount - 1);
        if (refCount === 0)
            stopAutoScan();
    }
    function getState() {
        refresh();
    }
    function refreshNetworkState() {
        refresh();
    }
    function refreshSavedWifiNetworks() {
        refresh();
    }
    function refreshVpnProfiles() {
        refresh();
    }
    function refreshVpnActive() {
        refresh();
    }

    function scanWifi() {
        if (!networkAvailable || isScanning || !wifiEnabled)
            return;
        isScanning = true;
        const args = ["device", "wifi", "rescan"].concat(effectiveWifiDevice ? ["ifname", effectiveWifiDevice] : []);
        // A scan right after another one is refused; the list is fresh enough then.
        nmcli(args, () => scanSettle.restart());
    }
    function scanWifiNetworks() {
        scanWifi();
    }
    function startAutoScan() {
        autoScan = true;
        autoRefreshEnabled = true;
        if (networkAvailable && wifiEnabled)
            scanWifi();
    }
    function stopAutoScan() {
        autoScan = false;
        autoRefreshEnabled = false;
    }

    // ── Wi-Fi ─────────────────────────────────────────────────────────────────────
    function savedFor(ssid) {
        return (_state?.savedWifiNetworks || []).find(n => n.ssid === ssid) || null;
    }
    function scanned(ssid) {
        return (_state?.wifiNetworks || []).find(n => n.ssid === ssid) || null;
    }

    function _startConnecting(ssid) {
        isConnecting = true;
        connectingSSID = ssid;
        connectionError = "";
        connectionStatus = "connecting";
        credentialsRequested = false;
    }
    function _connectDone(ssid, out, code, onSecrets) {
        isConnecting = false;
        connectingSSID = "";
        if (code === 0) {
            connectionError = "";
            connectionStatus = "connected";
            ToastService.showInfo(I18n.tr("Connected to %1", "wifi toast, %1 is the network name").arg(ssid));
            if (userPreference === "wifi")
                applyNetworkPreference("wifi");
        } else {
            const kind = NM.failureKind(out);
            connectionError = kind;
            lastConnectionError = NM.errorText(out);
            log.warn("Connecting to", ssid, "failed:", lastConnectionError);
            if (kind === "secrets" && onSecrets) {
                connectionStatus = "invalid_password";
                onSecrets();
            } else if (kind === "user-canceled") {
                connectionStatus = "cancelled";
            } else {
                connectionStatus = "failed";
                ToastService.showError(I18n.tr("Failed to connect to %1", "wifi error toast, %1 is the network name").arg(ssid), lastConnectionError);
            }
        }
        refresh();
    }

    function connectToWifi(ssid, password = "", username = "", anonymousIdentity = "", domainSuffixMatch = "", hidden = false, eapMethod = "", phase2Auth = "") {
        if (!networkAvailable || isConnecting || !ssid)
            return;
        const params = {
            ssid: ssid, username: username, anonymousIdentity: anonymousIdentity, domainSuffixMatch: domainSuffixMatch,
            hidden: hidden, eapMethod: eapMethod, phase2Auth: phase2Auth
        };
        const saved = savedFor(ssid);
        const net = scanned(ssid);
        const dev = effectiveWifiDevice;
        _startConnecting(ssid);

        // A saved network: bring its profile up (asking again if its password stopped working).
        if (!password && !username && saved) {
            run(_scriptUp, [saved.uuid].concat(dev ? ["ifname", dev] : []), (out, code) => {
                _connectDone(ssid, out, code, () => promptWifiSaved(ssid, saved, true));
            });
            return;
        }

        const enterprise = !!username || !!eapMethod || !!(net && net.enterprise);
        const secured = !!password || enterprise || !!(net && net.secured);
        if (secured && !password) {
            // The UI asks before connecting to a secured network; ask here too if it didn't.
            isConnecting = false;
            connectingSSID = "";
            connectionStatus = "";
            promptWifiNew(params, "", enterprise);
            return;
        }

        const args = ["type", "wifi", "con-name", ssid, "ssid", ssid].concat(dev ? ["ifname", dev] : []);
        if (hidden)
            args.push("802-11-wireless.hidden", "yes");
        if (enterprise) {
            const eap = eapMethod || "peap";
            args.push("802-11-wireless-security.key-mgmt", "wpa-eap", "802-1x.eap", eap, "802-1x.identity", username, "802-1x.password", "@SECRET@");
            if (phase2Auth && (eap === "peap" || eap === "ttls"))
                args.push("802-1x.phase2-auth", phase2Auth);
            if (anonymousIdentity)
                args.push("802-1x.anonymous-identity", anonymousIdentity);
            if (domainSuffixMatch)
                args.push("802-1x.domain-suffix-match", domainSuffixMatch);
        } else if (password) {
            const km = NM.keyMgmtFor(net ? net.security : "WPA2");
            if (km === "wep")
                args.push("802-11-wireless-security.key-mgmt", "none", "802-11-wireless-security.wep-key-type", "key", "802-11-wireless-security.wep-key0", "@SECRET@");
            else
                args.push("802-11-wireless-security.key-mgmt", km === "sae" ? "sae" : "wpa-psk", "802-11-wireless-security.psk", "@SECRET@");
        }
        // A new profile that fails is deleted again, so a wrong password isn't kept.
        run(_scriptAddUp, args, (out, code) => {
            _connectDone(ssid, out, code, () => promptWifiNew(params, "wrong-password", enterprise));
        }, {
            NM_SECRET: password || "",
            NM_DELETE_ON_FAIL: saved ? "" : "1"
        });
    }

    function _newToken(entry) {
        _promptCounter++;
        const token = "nm-" + Date.now() + "-" + _promptCounter;
        const prompts = Object.assign({}, _prompts);
        prompts[token] = entry;
        _prompts = prompts;
        return token;
    }
    function _ask(token, name, setting, fields, reason, connType, vpnService) {
        credentialsToken = token;
        credentialsSSID = name;
        credentialsSetting = setting;
        credentialsFields = fields;
        credentialsHints = [];
        credentialsReason = reason;
        credentialsRequested = true;
        credentialsNeeded(token, name, setting, fields, [], reason, connType, name, vpnService, []);
    }
    function promptWifiNew(params, reason, enterprise) {
        const token = _newToken({ kind: "wifi-new", params: params });
        _ask(token, params.ssid, enterprise ? "802-1x" : "802-11-wireless-security", enterprise ? ["identity", "password"] : ["psk"], reason, "802-11-wireless", "");
    }
    function promptWifiSaved(ssid, saved, wrong) {
        const token = _newToken({ kind: "wifi-saved", ssid: ssid, uuid: saved.uuid, enterprise: !!saved.enterprise });
        _ask(token, ssid, saved.enterprise ? "802-1x" : "802-11-wireless-security", saved.enterprise ? ["identity", "password"] : ["psk"], wrong ? "wrong-password" : "", "802-11-wireless", "");
    }

    function submitCredentials(token, secrets, save) {
        const entry = _prompts[token];
        credentialsRequested = false;
        if (!entry)
            return;
        const prompts = Object.assign({}, _prompts);
        delete prompts[token];
        _prompts = prompts;
        secrets = secrets || {};
        const password = secrets.psk || secrets.password || "";

        if (entry.kind === "wifi-new") {
            const p = entry.params;
            connectToWifi(p.ssid, password, secrets.identity || p.username, p.anonymousIdentity, p.domainSuffixMatch, p.hidden, p.eapMethod, p.phase2Auth);
            return;
        }
        if (entry.kind === "wifi-saved") {
            if (isConnecting)
                return;
            _startConnecting(entry.ssid);
            const done = (out, code) => _connectDone(entry.ssid, out, code, () => promptWifiSaved(entry.ssid, { uuid: entry.uuid, enterprise: entry.enterprise }, true));
            if (save) {
                const args = [entry.uuid].concat(entry.enterprise ? (secrets.identity ? ["802-1x.identity", secrets.identity] : []).concat(["802-1x.password", "@SECRET@"]) : ["802-11-wireless-security.psk", "@SECRET@"]);
                run(_scriptModUp, args, done, { NM_SECRET: password });
            } else {
                const lines = entry.enterprise ? (secrets.identity ? ["802-1x.identity:" + secrets.identity] : []).concat(["802-1x.password:" + password]) : ["802-11-wireless-security.psk:" + password];
                run(_scriptUpSecrets, [entry.uuid], done, { NM_SECRET: lines.join("\n") });
            }
            return;
        }
        if (entry.kind === "vpn") {
            vpnIsBusy = true;
            pendingVpnUuid = entry.uuid;
            const done = (out, code) => _vpnDone(entry.uuid, out, code);
            if (save)
                run(_scriptModUp, [entry.uuid, "+vpn.data", "password-flags=0", "vpn.secrets", "password=@SECRET@"], done, { NM_SECRET: password });
            else
                run(_scriptUpSecrets, [entry.uuid], done, { NM_SECRET: "vpn.secrets.password:" + password });
        }
    }

    function cancelCredentials(token) {
        const entry = _prompts[token];
        credentialsRequested = false;
        if (!entry)
            return;
        const prompts = Object.assign({}, _prompts);
        delete prompts[token];
        _prompts = prompts;
        if (entry.kind === "vpn") {
            vpnIsBusy = false;
            pendingVpnUuid = "";
        } else {
            connectionStatus = "cancelled";
        }
    }

    function disconnectWifi() {
        const dev = effectiveWifiDevice || wifiInterface;
        if (!networkAvailable || !dev)
            return;
        nmcli(["device", "disconnect", dev], (out, code) => {
            if (code !== 0) {
                ToastService.showError(I18n.tr("Failed to disconnect WiFi"), NM.errorText(out));
            } else {
                ToastService.showInfo(I18n.tr("Disconnected from WiFi"));
                currentWifiSSID = "";
                connectionStatus = "";
            }
            refresh();
        });
    }

    function forgetWifiNetwork(ssid) {
        const saved = savedFor(ssid);
        if (!networkAvailable || !saved)
            return;
        forgetSSID = ssid;
        nmcli(["connection", "delete"].concat(saved.uuids), (out, code) => {
            forgetSSID = "";
            if (code !== 0) {
                ToastService.showError(I18n.tr("Couldn't forget %1").arg(ssid), NM.errorText(out));
            } else {
                ToastService.showInfo(I18n.tr("Forgot network %1", "toast after removing a saved wifi network, %1 is its name").arg(ssid));
                if (currentWifiSSID === ssid)
                    currentWifiSSID = "";
            }
            refresh();
        });
    }

    function setWifiAutoconnect(ssid, autoconnect) {
        const saved = savedFor(ssid);
        if (!networkAvailable || !saved)
            return;
        let left = saved.uuids.length;
        let failed = "";
        for (const uuid of saved.uuids) {
            nmcli(["connection", "modify", uuid, "connection.autoconnect", autoconnect ? "yes" : "no"], (out, code) => {
                if (code !== 0)
                    failed = NM.errorText(out);
                if (--left > 0)
                    return;
                if (failed)
                    ToastService.showError(I18n.tr("Failed to update autoconnect"), failed);
                else
                    ToastService.showInfo(autoconnect ? I18n.tr("Autoconnect enabled") : I18n.tr("Autoconnect disabled"));
                refresh();
            });
        }
    }

    function toggleWifiRadio() {
        if (!networkAvailable || wifiToggling)
            return;
        wifiToggling = true;
        const on = !wifiEnabled;
        nmcli(["radio", "wifi", on ? "on" : "off"], (out, code) => {
            wifiToggling = false;
            if (code !== 0) {
                log.warn("Failed to toggle WiFi:", out);
                ToastService.showError(on ? I18n.tr("Failed to enable WiFi") : I18n.tr("Failed to disable WiFi"), NM.errorText(out));
            } else {
                wifiEnabled = on;
                ToastService.showInfo(on ? I18n.tr("WiFi enabled") : I18n.tr("WiFi disabled"));
            }
            refresh();
        });
    }

    function enableWifiDevice() {
        if (!networkAvailable)
            return;
        nmcli(["radio", "wifi", "on"], (out, code) => {
            if (code !== 0)
                ToastService.showError(I18n.tr("Failed to enable WiFi"), NM.errorText(out));
            else
                ToastService.showInfo(I18n.tr("WiFi enabled"));
            refresh();
        });
    }

    function setWifiDeviceOverride(deviceName) {
        SessionData.setWifiDeviceOverride(deviceName || "");
        if (networkAvailable && wifiEnabled)
            Qt.callLater(scanWifi);
    }

    // ── Info ──────────────────────────────────────────────────────────────────────
    function fetchNetworkInfo(ssid) {
        networkInfoSSID = ssid;
        const aps = (_state?.accessPoints || []).filter(a => a.ssid === ssid);
        const saved = !!savedFor(ssid);
        formatNetworkInfo({
            bands: aps.map(a => ({
                        frequency: a.frequency, channel: a.channel, rate: a.rate, signal: a.signal, bssid: a.bssid, mode: a.mode,
                        secured: a.secured, saved: saved, connected: a.inUse
                    }))
        });
        networkInfoLoading = false;
    }

    function formatNetworkInfo(info) {
        let details = "";
        if (!info || !info.bands || info.bands.length === 0) {
            details = "Network information not found or network not available.";
        } else {
            for (const band of info.bands) {
                const freqGHz = band.frequency / 1000;
                let bandName = "Unknown";
                if (band.frequency >= 2400 && band.frequency <= 2500)
                    bandName = "2.4 GHz";
                else if (band.frequency >= 5000 && band.frequency < 5925)
                    bandName = "5 GHz";
                else if (band.frequency >= 5925)
                    bandName = "6 GHz";
                const statusPrefix = band.connected ? "● " : "  ";
                const statusSuffix = band.connected ? " (Connected)" : "";
                details += statusPrefix + bandName + statusSuffix + " - " + band.signal + "%\\n";
                details += "  Channel " + band.channel + " (" + freqGHz.toFixed(1) + " GHz) • " + band.rate + " Mbit/s\\n";
                details += "  BSSID: " + band.bssid + "\\n";
                details += "  Mode: " + band.mode + "\\n";
                details += "  Security: " + (band.secured ? "Secured" : "Open") + "\\n";
                if (band.saved)
                    details += "  Status: Saved network\\n";
                details += "\\n";
            }
        }
        networkInfoDetails = details;
    }

    function fetchWiredNetworkInfo(uuid) {
        if (!networkAvailable)
            return;
        networkWiredInfoUUID = uuid;
        networkWiredInfoLoading = true;
        networkWiredInfoDetails = "Loading network information...";
        const dev = (ethernetDevices.find(d => d.connectionUuid === uuid) || ethernetDevices.find(d => d.connected) || ethernetDevices[0] || {}).name;
        if (!dev) {
            networkWiredInfoLoading = false;
            networkWiredInfoDetails = "Network information not found or network not available.";
            return;
        }
        run("exec 2>/dev/null; LC_ALL=C nmcli -t -e no -f GENERAL.DEVICE,GENERAL.DRIVER,GENERAL.HWADDR,CAPABILITIES.SPEED,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,IP6.ADDRESS,IP6.GATEWAY,IP6.DNS device show \"$1\"", [dev], (out, code) => {
            networkWiredInfoLoading = false;
            if (code !== 0)
                networkWiredInfoDetails = "Failed to fetch network information";
            else
                formatWiredNetworkInfo(NM.parseDeviceInfo(out));
        });
    }

    function formatWiredNetworkInfo(info) {
        let details = "";
        details += "Interface: " + info.iface + "\\n";
        details += "Driver: " + info.driver + "\\n";
        details += "MAC Addr: " + info.hwAddr + "\\n";
        details += "Speed: " + info.speed + " Mb/s\\n\\n";
        details += "IPv4 information:\\n";
        for (const ip4 of info.IPv4s.ips)
            details += "    IPv4 address: " + ip4 + "\\n";
        details += "    Gateway: " + info.IPv4s.gateway + "\\n";
        details += "    DNS: " + info.IPv4s.dns + "\\n";
        if (info.IPv6s.ips.length > 0) {
            details += "\\nIPv6 information:\\n";
            for (const ip6 of info.IPv6s.ips)
                details += "    IPv6 address: " + ip6 + "\\n";
            if (info.IPv6s.gateway.length > 0)
                details += "    Gateway: " + info.IPv6s.gateway + "\\n";
            if (info.IPv6s.dns.length > 0)
                details += "    DNS: " + info.IPv6s.dns + "\\n";
        }
        networkWiredInfoDetails = details;
    }

    function getNetworkInfo(ssid) {
        const network = wifiNetworks.find(n => n.ssid === ssid);
        if (!network)
            return null;
        return {
            "ssid": network.ssid,
            "signal": network.signal,
            "secured": network.secured,
            "saved": network.saved,
            "connected": network.connected,
            "bssid": network.bssid
        };
    }

    function getWiredNetworkInfo(uuid) {
        return wiredConnections.find(n => n.uuid === uuid) ? {
            "uuid": uuid
        } : null;
    }

    // ── Ethernet and mobile data ──────────────────────────────────────────────────
    function _activate(uuid) {
        if (!networkAvailable || isConnecting)
            return;
        isConnecting = true;
        connectionError = "";
        connectionStatus = "connecting";
        run(_scriptUp, [uuid], (out, code) => {
            isConnecting = false;
            if (code !== 0) {
                connectionError = NM.errorText(out);
                lastConnectionError = connectionError;
                connectionStatus = "failed";
                ToastService.showError(I18n.tr("Failed to activate configuration"), connectionError);
            } else {
                connectionError = "";
                connectionStatus = "connected";
                ToastService.showInfo(I18n.tr("Configuration activated"));
            }
            refresh();
        });
    }
    function connectToSpecificWiredConfig(uuid) {
        _activate(uuid);
    }
    function connectToSpecificCellularConfig(uuid) {
        _activate(uuid);
    }

    function _deviceCommand(verb, dev, errorTitle) {
        if (!networkAvailable || !dev)
            return;
        nmcli(["device", verb, dev], (out, code) => {
            if (code !== 0)
                ToastService.showError(errorTitle, NM.errorText(out));
            refresh();
        });
    }
    function disconnectEthernetDevice(deviceName) {
        _deviceCommand("disconnect", deviceName, I18n.tr("Couldn't disconnect"));
    }
    function disconnectCellularDevice(deviceName) {
        _deviceCommand("disconnect", deviceName, I18n.tr("Couldn't disconnect"));
    }
    function connectCellular() {
        const modem = cellularDevices.find(d => !d.connected) || cellularDevices[0];
        if (!modem)
            return;
        _deviceCommand("connect", modem.name, I18n.tr("Failed to activate configuration"));
    }

    function toggleNetworkConnection(type) {
        if (!networkAvailable)
            return;
        if (type === "ethernet") {
            if (ethernetConnected) {
                for (const d of ethernetDevices.filter(d => d.connected))
                    disconnectEthernetDevice(d.name);
            } else {
                const d = ethernetDevices.find(d => d.state === "disconnected");
                if (d)
                    _deviceCommand("connect", d.name, I18n.tr("Failed to activate configuration"));
            }
        } else if (type === "cellular") {
            if (cellularConnected) {
                for (const d of cellularDevices.filter(d => d.connected))
                    disconnectCellularDevice(d.name);
            } else {
                connectCellular();
            }
        }
    }

    function toggleCellularRadio() {
        if (!networkAvailable || cellularToggling)
            return;
        cellularToggling = true;
        const on = !cellularEnabled;
        nmcli(["radio", "wwan", on ? "on" : "off"], (out, code) => {
            cellularToggling = false;
            if (code !== 0) {
                ToastService.showError(I18n.tr("Failed to toggle cellular"), NM.errorText(out));
            } else {
                cellularEnabled = on;
                ToastService.showInfo(on ? I18n.tr("Cellular enabled") : I18n.tr("Cellular disabled"));
            }
            refresh();
        });
    }

    // Which kind of connection wins when several are up: a lower route metric on that
    // kind's saved profiles (50; the others back to NetworkManager's defaults).
    function setNetworkPreference(preference) {
        SettingsData.set("networkPreference", preference);
        if (networkAvailable)
            applyNetworkPreference(preference);
    }
    function applyNetworkPreference(preference) {
        changingPreference = true;
        targetPreference = preference;
        run('exec 2>&1; export LC_ALL=C; pref=$1; '
            + 'nmcli -t -f UUID,TYPE,DEVICE connection show | while IFS=: read -r u t d; do '
            + 'case $t in 802-3-ethernet) k=ethernet;; 802-11-wireless) k=wifi;; gsm|cdma) k=cellular;; *) continue;; esac; '
            + 'm=-1; [ "$k" = "$pref" ] && m=50; '
            + '[ "$(nmcli -g ipv4.route-metric connection show "$u")" = "$m" ] && continue; '
            + 'nmcli connection modify "$u" ipv4.route-metric "$m" ipv6.route-metric "$m" || continue; '
            + '[ -n "$d" ] && nmcli device reapply "$d" >/dev/null; done; exit 0', [preference], (out, code) => {
            changingPreference = false;
            targetPreference = "";
            if (code !== 0)
                log.warn("Failed to set network preference:", out);
            refresh();
        });
    }

    // ── Hotspot ───────────────────────────────────────────────────────────────────
    function configureHotspot(ssid, password = "", device = "", band = "", callback = null) {
        if (!hotspotSupported || hotspotBusy)
            return false;
        hotspotBusy = true;
        hotspotError = "";
        const nmBand = band === "5" || band === "a" ? "a" : band === "2.4" || band === "bg" ? "bg" : "";
        let args;
        if (hotspotUuid) {
            args = ["connection", "modify", hotspotUuid, "802-11-wireless.ssid", ssid, "802-11-wireless.band", nmBand, "connection.interface-name", device || ""];
            args = password ? args.concat(["802-11-wireless-security.key-mgmt", "wpa-psk", "802-11-wireless-security.psk", "@SECRET@"]) : args.concat(["remove", "802-11-wireless-security"]);
        } else {
            args = ["connection", "add", "type", "wifi", "con-name", "Hotspot", "autoconnect", "no", "ssid", ssid].concat(device ? ["ifname", device] : []).concat(["802-11-wireless.mode", "ap", "ipv4.method", "shared", "ipv6.method", "shared"]).concat(nmBand ? ["802-11-wireless.band", nmBand] : []);
            if (password)
                args = args.concat(["802-11-wireless-security.key-mgmt", "wpa-psk", "802-11-wireless-security.proto", "rsn", "802-11-wireless-security.pairwise", "ccmp", "802-11-wireless-security.group", "ccmp", "802-11-wireless-security.psk", "@SECRET@"]);
        }
        nmcli(args, (out, code) => {
            hotspotBusy = false;
            const response = code === 0 ? { result: true } : { error: NM.errorText(out) };
            if (response.error) {
                hotspotError = response.error;
                ToastService.showError(I18n.tr("Failed to configure hotspot", "hotspot configuration error title"), response.error);
            }
            refresh(() => {
                if (callback)
                    callback(response);
            });
        }, { NM_SECRET: password || "" });
        return true;
    }

    function startHotspot(callback = null) {
        if (!hotspotAvailable || hotspotBusy || !hotspotUuid)
            return false;
        hotspotBusy = true;
        hotspotError = "";
        run(_scriptUp, [hotspotUuid], (out, code) => {
            hotspotBusy = false;
            const response = code === 0 ? { result: true } : { error: NM.errorText(out) };
            if (response.error) {
                hotspotError = response.error;
                ToastService.showError(I18n.tr("Failed to start hotspot", "hotspot start error title"), hotspotErrorMessage(NM.failureKind(out) === "ip-config" ? "hotspot-ip-config-failed" : "", response.error));
            }
            refresh();
            if (callback)
                callback(response);
        });
        return true;
    }

    function stopHotspot(callback = null) {
        if (!hotspotSupported || hotspotBusy || !hotspotUuid)
            return false;
        hotspotBusy = true;
        hotspotError = "";
        nmcli(["connection", "down", hotspotUuid], (out, code) => {
            hotspotBusy = false;
            const response = code === 0 ? { result: true } : { error: NM.errorText(out) };
            if (response.error) {
                hotspotError = response.error;
                ToastService.showError(I18n.tr("Failed to stop hotspot", "hotspot stop error title"), response.error);
            }
            refresh();
            if (callback)
                callback(response);
        });
        return true;
    }

    function configureAndStartHotspot(ssid, password = "", device = "", band = "", callback = null) {
        return configureHotspot(ssid, password, device, band, response => {
            if (response.error) {
                if (callback)
                    callback(response);
                return;
            }
            if (!startHotspot(callback) && callback)
                callback({ error: "hotspot not available" });
        });
    }

    function getHotspotSecrets(callback) {
        if (!hotspotSupported || !hotspotUuid) {
            if (callback)
                callback({ error: "hotspot not configured" });
            return false;
        }
        run("exec 2>/dev/null; nmcli -s -t -e yes -f 802-11-wireless.ssid,802-11-wireless-security.psk connection show \"$1\"", [hotspotUuid], (out, code) => {
            if (!callback)
                return;
            if (code !== 0) {
                callback({ error: "couldn't read the hotspot's password" });
                return;
            }
            const v = {};
            for (const line of out.split("\n")) {
                const kv = NM.splitTerse(line);
                if (kv.length >= 2)
                    v[kv[0]] = kv.slice(1).join(":");
            }
            callback({ result: { ssid: v["802-11-wireless.ssid"] || hotspotSSID, password: v["802-11-wireless-security.psk"] || "", secured: hotspotSecured } });
        });
        return true;
    }

    function hotspotTargetWouldDisconnectWifi(device, band = "") {
        const devices = wifiDevices || [];
        const active = devices.find(d => d.connected && d.connectionUuid !== hotspotUuid);
        if (!active)
            return false;
        if (device) {
            const target = devices.find(d => d.name === device);
            return target ? target.connected : device === active.name;
        }
        if (band)
            return true;
        return !devices.some(d => d.apCapable && !d.connected && d.state === "disconnected" && d.name !== active.name);
    }

    function hotspotErrorMessage(code, fallback) {
        switch (code) {
        case "hotspot-ip-config-failed":
            return I18n.tr("IP sharing setup failed. Check that %1 is installed.", "hotspot IP configuration failure message, %1 is a package name").arg("dnsmasq");
        case "hotspot-supplicant-failed":
            return I18n.tr("The WiFi adapter could not start access point mode.", "hotspot adapter failure message");
        default:
            return fallback || I18n.tr("Hotspot activation failed.", "generic hotspot activation failure message");
        }
    }

    // ── VPN ───────────────────────────────────────────────────────────────────────
    function vpnStateForUuid(uuid) {
        if (!uuid)
            return "";
        const match = vpnActive.find(v => v.uuid === uuid);
        return match ? (match.state || "") : "";
    }
    function isVpnConnectingUuid(uuid) {
        return vpnStateForUuid(uuid) === "activating" || (vpnIsBusy && pendingVpnUuid === uuid);
    }
    function isActiveVpnUuid(uuid) {
        return activeUuids.indexOf(uuid) !== -1;
    }
    function _profileFor(uuidOrName) {
        return vpnProfiles.find(p => p.uuid === uuidOrName) || vpnProfiles.find(p => p.name === uuidOrName) || null;
    }

    function _vpnDone(uuid, out, code) {
        vpnIsBusy = false;
        pendingVpnUuid = "";
        if (code === 0) {
            vpnError = "";
            vpnErrorUuid = "";
        } else {
            const profile = _profileFor(uuid);
            if (NM.failureKind(out) === "secrets" && profile && profile.type === "vpn") {
                const token = _newToken({ kind: "vpn", uuid: profile.uuid });
                _ask(token, profile.name, "vpn", ["password"], "", "vpn", profile.serviceType);
            } else {
                vpnError = NM.errorText(out) || I18n.tr("Failed to connect VPN");
                vpnErrorUuid = uuid;
                const name = profile ? profile.name : I18n.tr("VPN", "virtual private network, widget and page title");
                ToastService.showError(I18n.tr("%1: %2", "vpn error toast, %1 is the vpn name, %2 is the error").arg(name).arg(vpnError));
            }
        }
        refresh();
    }

    function connectVpn(uuidOrName, singleActive = false) {
        if (!vpnAvailable || vpnIsBusy)
            return;
        const profile = _profileFor(uuidOrName);
        const uuid = profile ? profile.uuid : uuidOrName;
        vpnIsBusy = true;
        pendingVpnUuid = uuid;
        vpnError = "";
        vpnErrorUuid = "";
        const others = singleActive ? activeUuids.filter(u => u !== uuid) : [];
        const up = () => run(_scriptUp, [uuid], (out, code) => _vpnDone(uuid, out, code));
        if (others.length > 0)
            nmcli(["connection", "down"].concat(others), up);
        else
            up();
    }
    function connect(uuidOrName, singleActive = false) {
        connectVpn(uuidOrName, singleActive);
    }

    function disconnectVpn(uuidOrName) {
        if (!vpnAvailable || vpnIsBusy)
            return;
        const profile = _profileFor(uuidOrName);
        vpnIsBusy = true;
        pendingVpnUuid = "";
        nmcli(["connection", "down", profile ? profile.uuid : uuidOrName], (out, code) => {
            vpnIsBusy = false;
            if (code !== 0)
                ToastService.showError(I18n.tr("Failed to disconnect VPN"), NM.errorText(out));
            refresh();
        });
    }
    function disconnect(uuidOrName) {
        disconnectVpn(uuidOrName);
    }

    function disconnectAllVpns() {
        if (!vpnAvailable || vpnIsBusy || activeUuids.length === 0)
            return;
        vpnIsBusy = true;
        pendingVpnUuid = "";
        nmcli(["connection", "down"].concat(activeUuids), (out, code) => {
            vpnIsBusy = false;
            if (code !== 0)
                ToastService.showError(I18n.tr("Failed to disconnect VPNs"), NM.errorText(out));
            refresh();
        });
    }
    function disconnectAllActive() {
        disconnectAllVpns();
    }

    function toggleVpn(uuid) {
        if (uuid) {
            if (isActiveVpnUuid(uuid))
                disconnectVpn(uuid);
            else
                connectVpn(uuid);
            return;
        }
        if (vpnConnected) {
            disconnectAllVpns();
            return;
        }
        const target = (lastConnectedVpnUuid && _profileFor(lastConnectedVpnUuid)) ? lastConnectedVpnUuid : (vpnProfiles.length > 0 ? vpnProfiles[0].uuid : "");
        if (target)
            connectVpn(target);
    }
    function toggle(uuid) {
        toggleVpn(uuid);
    }

    // ── QR codes ──────────────────────────────────────────────────────────────────
    // callback({result: [png path]} or {error}); deleteQrCode(path) removes it again.
    function qrCodeForText(text, callback) {
        if (!qrAvailable) {
            callback({ error: I18n.tr("QR codes need the qrencode package") });
            return;
        }
        run('umask 077; f=$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/archelon-qr.XXXXXX.png") || exit 1; '
            + 'printf "%s" "$NM_SECRET" | qrencode -t PNG -s 10 -m 2 -o "$f" 2>/dev/null || { rm -f "$f"; exit 1; }; echo "$f"', [], (out, code) => {
            const path = out.trim().split("\n").pop();
            callback(code === 0 && path ? { result: [path] } : { error: I18n.tr("qrencode failed") });
        }, { NM_SECRET: text });
    }
    function qrCodeForWifi(ssid, callback) {
        const saved = savedFor(ssid);
        if (!saved) {
            callback({ error: I18n.tr("%1 isn't a saved network").arg(ssid) });
            return;
        }
        run("exec 2>/dev/null; nmcli -s -t -e yes -f 802-11-wireless-security.key-mgmt,802-11-wireless-security.psk,802-11-wireless-security.wep-key0 connection show \"$1\"", [saved.uuid], (out, code) => {
            const v = {};
            for (const line of out.split("\n")) {
                const kv = NM.splitTerse(line);
                if (kv.length >= 2)
                    v[kv[0]] = kv.slice(1).join(":");
            }
            const km = v["802-11-wireless-security.key-mgmt"] || "";
            if (km === "wpa-eap") {
                callback({ error: I18n.tr("Work and school networks can't be shared with a QR code") });
                return;
            }
            const pass = v["802-11-wireless-security.psk"] || v["802-11-wireless-security.wep-key0"] || "";
            qrCodeForText(NM.wifiQrPayload(ssid, pass, km), callback);
        });
    }
    function deleteQrCode(path) {
        if (path && String(path).indexOf("/archelon-qr.") >= 0)
            Quickshell.execDetached(["rm", "-f", "--", path]);
    }
}
