pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import qs.Common
import qs.Services

Singleton {
    id: root

    readonly property var log: Log.scoped("BluetoothService")
    readonly property var adapters: Bluetooth.adapters?.values ?? []
    readonly property BluetoothAdapter adapter: adapters.find(a => a.dbusPath === SessionData.bluetoothAdapterOverride) ?? Bluetooth.defaultAdapter
    readonly property bool available: adapter !== null
    readonly property bool enabled: (adapter && adapter.enabled) ?? false
    readonly property bool discovering: (adapter && adapter.discovering) ?? false
    // BlueZ's D-Bus objects (codecs) are read with busctl and watched with gdbus monitor.
    readonly property bool dbusBridgeAvailable: true
    property bool wpexecAvailable: false
    property bool wpexecChecked: false
    property var pendingCodecActions: []
    property bool _codecSignalsSubscribed: false
    readonly property string bluezService: "org.bluez"
    readonly property string mediaTransportIface: "org.bluez.MediaTransport1"
    readonly property string mediaEndpointIface: "org.bluez.MediaEndpoint1"
    readonly property string objectManagerIface: "org.freedesktop.DBus.ObjectManager"
    readonly property string propertiesIface: "org.freedesktop.DBus.Properties"
    readonly property string cardProfileScript: Quickshell.shellDir + "/scripts/bluez-card-profile.lua"
    readonly property bool codecControlAvailable: wpexecChecked && wpexecAvailable
    readonly property var devices: adapter ? adapter.devices : null
    // A real pairing agent (PIN, passkey, code comparison): bluetoothctl's, see below.
    readonly property bool enhancedPairingAvailable: pairingAgent.running && agentRegistered
    readonly property bool connected: {
        if (!adapter || !adapter.devices) {
            return false;
        }

        let isConnected = false;
        adapter.devices.values.forEach(dev => {
            if (dev.connected)
                isConnected = true;
        });
        return isConnected;
    }
    readonly property bool connecting: {
        if (!adapter || !adapter.devices) {
            return false;
        }

        let busy = false;
        adapter.devices.values.forEach(dev => {
            if (!dev)
                return;
            if (dev.pairing || dev.state === BluetoothDeviceState.Connecting)
                busy = true;
        });
        return busy;
    }
    readonly property var pairedDevices: {
        if (!adapter || !adapter.devices) {
            return [];
        }

        return adapter.devices.values.filter(dev => {
            return dev && (dev.paired || dev.trusted);
        });
    }
    readonly property var allDevicesWithBattery: {
        if (!adapter || !adapter.devices) {
            return [];
        }

        return adapter.devices.values.filter(dev => {
            return dev && dev.batteryAvailable && dev.battery > 0;
        });
    }

    readonly property bool hasConnectedAudioDevice: {
        if (!adapter?.devices)
            return false;
        return adapter.devices.values.some(dev => dev?.connected && isAudioDevice(dev));
    }

    onHasConnectedAudioDeviceChanged: {
        if (hasConnectedAudioDevice) {
            maybeSubscribeCodecSignals();
            return;
        }
        unsubscribeCodecSignals();
    }

    Component.onCompleted: maybeSubscribeCodecSignals()

    function setBluetoothEnabled(enabled) {
        if (adapter)
            adapter.enabled = enabled;
    }

    function toggleBluetooth() {
        setBluetoothEnabled(!enabled);
    }

    function whenCodecBackendReady(action) {
        if (wpexecChecked) {
            action();
            return;
        }

        const actions = pendingCodecActions.slice();
        actions.push(action);
        pendingCodecActions = actions;
        if (!detectWpexecProcess.running)
            detectWpexecProcess.running = true;
    }

    function maybeSubscribeCodecSignals() {
        if (!dbusBridgeAvailable || _codecSignalsSubscribed || !hasConnectedAudioDevice)
            return;
        _codecSignalsSubscribed = true;
    }

    function unsubscribeCodecSignals() {
        _codecSignalsSubscribed = false;
    }

    // BlueZ signals while an audio device is connected, e.g.
    //   /org/bluez/hci0/dev_AA_BB_CC_DD_EE_FF/sep1/fd0: org.freedesktop.DBus.Properties.PropertiesChanged ('org.bluez.MediaTransport1', ...)
    //   /: org.freedesktop.DBus.ObjectManager.InterfacesAdded (objectpath '/org/bluez/hci0/dev_.../sep1/fd0', ...)
    Process {
        id: bluezMonitor
        running: root._codecSignalsSubscribed
        command: ["gdbus", "monitor", "--system", "--dest", "org.bluez"]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: line => {
                const path = (line.match(/\/org\/bluez\/hci\d+\/dev_[0-9A-Fa-f_]+/) || [])[0];
                if (!path)
                    return;
                const member = line.includes("ObjectManager.InterfacesAdded") ? "InterfacesAdded" : line.includes("ObjectManager.InterfacesRemoved") ? "InterfacesRemoved" : line.includes("Properties.PropertiesChanged") ? "PropertiesChanged" : "";
                const iface = (line.match(/PropertiesChanged \('([^']+)'/) || [])[1] || "";
                root.handleCodecDbusSignal({
                    path: path,
                    member: member,
                    body: [iface]
                });
            }
        }
    }

    // busctl --json=short wraps every variant as {type, data}.
    function _unwrapVariants(v) {
        if (v && typeof v === "object" && !Array.isArray(v) && "type" in v && "data" in v && Object.keys(v).length === 2)
            return _unwrapVariants(v.data);
        if (Array.isArray(v))
            return v.map(x => _unwrapVariants(x));
        if (v && typeof v === "object") {
            const out = {};
            for (const k in v)
                out[k] = _unwrapVariants(v[k]);
            return out;
        }
        return v;
    }

    function handleCodecDbusSignal(data) {
        if (!data?.path || !data.path.includes("/dev_"))
            return;

        const member = data.member || "";
        if (member !== "InterfacesAdded" && member !== "InterfacesRemoved" && member !== "PropertiesChanged")
            return;

        if (member === "PropertiesChanged" && data.body?.[0] !== mediaTransportIface && data.body?.[0] !== mediaEndpointIface)
            return;

        const device = deviceForDbusPath(data.path);
        if (device && device.connected && isAudioDevice(device))
            Qt.callLater(() => root.refreshDeviceCodec(device));
    }

    function deviceForDbusPath(path) {
        if (!path || !adapter?.devices)
            return null;
        const match = path.match(/\/dev_([0-9A-Fa-f_]+)/);
        if (!match)
            return null;
        const address = match[1].replace(/_/g, ":").toUpperCase();
        return adapter.devices.values.find(d => (d.address || "").toUpperCase() === address) ?? null;
    }

    function bytesFromDbusValue(value) {
        if (!value)
            return [];
        if (Array.isArray(value))
            return value.map(v => Number(v) & 0xff);
        if (typeof value === "string") {
            try {
                const decoded = Qt.atob(value);
                if (decoded instanceof ArrayBuffer) {
                    return Array.from(new Uint8Array(decoded));
                }
                const bytes = [];
                for (let i = 0; i < decoded.length; i++)
                    bytes.push(decoded.charCodeAt(i) & 0xff);
                return bytes;
            } catch (e) {
                return [];
            }
        }
        return [];
    }

    function codecNameFromBluez(codecId, configValue) {
        const id = Number(codecId);
        if (id === 0x00)
            return "SBC";
        if (id === 0x01)
            return "MPEG12";
        if (id === 0x02)
            return "AAC";
        if (id === 0x04)
            return "ATRAC";
        if (id === 0xFF) {
            const bytes = bytesFromDbusValue(configValue);
            if (bytes.length >= 6) {
                const vendor = bytes[0] | (bytes[1] << 8) | (bytes[2] << 16) | (bytes[3] << 24);
                const vendorCodec = bytes[4] | (bytes[5] << 8);
                if (vendor === 0x0000004f && vendorCodec === 0x0001)
                    return "APTX";
                if (vendor === 0x000000d7 && vendorCodec === 0x0024)
                    return "APTX_HD";
                if (vendor === 0x0000000a && vendorCodec === 0x0002)
                    return "APTX";
                if (vendor === 0x0000012d && vendorCodec === 0x00aa)
                    return "LDAC";
                if (vendor === 0x0000053a && vendorCodec === 0x4c35)
                    return "LHDC_V5";
                if (vendor === 0x0000053a && vendorCodec === 0x4c33)
                    return "LHDC_V3";
            }
            return "VENDOR";
        }
        return "";
    }

    function queryBluezCodecState(device, callback) {
        if (!dbusBridgeAvailable || !device) {
            callback([], "");
            return;
        }

        const devicePath = getDevicePath(device);
        if (!devicePath) {
            callback([], "");
            return;
        }

        Proc.runCommand(null, ["busctl", "--json=short", "call", bluezService, "/", objectManagerIface, "GetManagedObjects"], (output, exitCode) => {
            let objects = null;
            try {
                objects = exitCode === 0 ? root._unwrapVariants(JSON.parse(output).data[0]) : null;
            } catch (e) {
                objects = null;
            }
            if (!objects) {
                callback([], "");
                return;
            }

            const codecs = [];
            let current = "";

            for (const path in objects) {
                if (!path.startsWith(devicePath + "/"))
                    continue;
                const ifaces = objects[path] || {};
                const transport = ifaces[mediaTransportIface];
                if (transport) {
                    const name = codecNameFromBluez(transport.Codec, transport.Configuration);
                    if (name) {
                        current = root.getCodecInfo(name).name;
                        if (!codecs.some(c => c.name === current)) {
                            const info = root.getCodecInfo(name);
                            codecs.push({
                                "name": info.name,
                                "profile": info.name,
                                "codec": root.codecLiteralFor(name),
                                "description": info.description,
                                "qualityColor": info.qualityColor,
                                "category": root.codecCategory(info.name, info.name)
                            });
                        }
                    }
                }
                const endpoint = ifaces[mediaEndpointIface];
                if (endpoint) {
                    const name = codecNameFromBluez(endpoint.Codec, endpoint.Capabilities || endpoint.Configuration);
                    if (name) {
                        const info = root.getCodecInfo(name);
                        if (!codecs.some(c => c.name === info.name)) {
                            codecs.push({
                                "name": info.name,
                                "profile": info.name,
                                "codec": root.codecLiteralFor(name),
                                "description": info.description,
                                "qualityColor": info.qualityColor,
                                "category": root.codecCategory(info.name, info.name)
                            });
                        }
                    }
                }
            }

            callback(codecs, current);
        });
    }

    function hasRealName(device) {
        const name = device.name || device.deviceName || "";
        if (!name)
            return false;
        return name !== (device.address || "").replace(/:/g, "-");
    }

    function sortDevices(devices) {
        return devices.sort((a, b) => {
            const aName = a.name || a.deviceName || "";
            const bName = b.name || b.deviceName || "";
            const aAddr = a.address || "";
            const bAddr = b.address || "";

            const aHasRealName = hasRealName(a);
            const bHasRealName = hasRealName(b);

            if (aHasRealName && !bHasRealName)
                return -1;
            if (!aHasRealName && bHasRealName)
                return 1;

            if (aHasRealName && bHasRealName) {
                return aName.localeCompare(bName);
            }

            return aAddr.localeCompare(bAddr);
        });
    }

    function getDeviceIcon(device) {
        if (!device) {
            return "bluetooth";
        }

        const name = (device.name || device.deviceName || "").toLowerCase();
        const icon = (device.icon || "").toLowerCase();

        const audioKeywords = ["headset", "audio", "headphone", "airpod", "arctis"];
        if (audioKeywords.some(keyword => icon.includes(keyword) || name.includes(keyword))) {
            return "headset";
        }

        if (icon.includes("mouse") || name.includes("mouse")) {
            return "mouse";
        }

        if (icon.includes("keyboard") || name.includes("keyboard")) {
            return "keyboard";
        }

        const phoneKeywords = ["phone", "iphone", "android", "samsung"];
        if (phoneKeywords.some(keyword => icon.includes(keyword) || name.includes(keyword))) {
            return "smartphone";
        }

        if (icon.includes("watch") || name.includes("watch")) {
            return "watch";
        }

        if (icon.includes("speaker") || name.includes("speaker")) {
            return "speaker";
        }

        if (icon.includes("display") || name.includes("tv")) {
            return "tv";
        }

        return "bluetooth";
    }

    function canConnect(device) {
        if (!device) {
            return false;
        }

        return !device.paired && !device.pairing && !device.blocked;
    }

    function getSignalStrength(device) {
        if (!device || device.signalStrength === undefined || device.signalStrength <= 0) {
            return "Unknown";
        }

        const signal = device.signalStrength;
        if (signal >= 80) {
            return "Excellent";
        }
        if (signal >= 60) {
            return "Good";
        }
        if (signal >= 40) {
            return "Fair";
        }
        if (signal >= 20) {
            return "Poor";
        }

        return "Very Poor";
    }

    function isDeviceBusy(device) {
        if (!device) {
            return false;
        }
        return device.pairing || device.state === BluetoothDeviceState.Disconnecting || device.state === BluetoothDeviceState.Connecting;
    }

    function connectDeviceWithTrust(device) {
        if (!device) {
            return;
        }

        device.trusted = true;
        device.connect();
    }

    function pairDevice(device, callback) {
        if (!device) {
            if (callback)
                callback({
                    error: "Invalid device"
                });
            return;
        }

        // bluetoothctl's agent answers BlueZ's questions (through the pairing dialog), so
        // pair for real; trust and connect once paired.
        if (enhancedPairingAvailable) {
            pairingDevice = device;
            device.pair();
            if (callback)
                callback({
                    success: true
                });
            return;
        }

        // No agent: pairing works only with devices that ask nothing.
        device.trusted = true;
        device.connect();
        if (callback)
            callback({
                success: true
            });
    }

    function getCardName(device) {
        if (!device) {
            return "";
        }
        return `bluez_card.${device.address.replace(/:/g, "_")}`;
    }

    function deviceForNodeName(nodeName) {
        const match = (nodeName || "").match(/^bluez_(?:output|input|card)\.([0-9A-Fa-f_]+)/);
        if (!match)
            return null;
        const address = match[1].replace(/_/g, ":").toUpperCase();
        return Bluetooth.devices?.values?.find(d => (d.address || "").toUpperCase() === address) ?? null;
    }

    function getDevicePath(device) {
        if (!device || !device.address) {
            return "";
        }
        return device.dbusPath ?? "";
    }

    function isAudioDevice(device) {
        if (!device) {
            return false;
        }
        const icon = getDeviceIcon(device);
        return icon === "headset" || icon === "speaker";
    }

    function codecMap() {
        return {
            "LHDC_V5": {
                "name": "LHDC v5",
                "description": "Highest quality • Low latency",
                "qualityColor": "#4CAF50"
            },
            "LHDC_V3": {
                "name": "LHDC v3",
                "description": "High quality • Low latency",
                "qualityColor": "#FF9800"
            },
            "LDAC": {
                "name": "LDAC",
                "description": "Highest quality • Higher battery usage",
                "qualityColor": "#4CAF50"
            },
            "APTX_HD": {
                "name": "aptX HD",
                "description": "High quality • Balanced battery",
                "qualityColor": "#FF9800"
            },
            "APTX_LL": {
                "name": "aptX LL",
                "description": "Low latency • Gaming and video",
                "qualityColor": "#FF9800"
            },
            "APTX_ADAPTIVE": {
                "name": "aptX Adaptive",
                "description": "Adaptive quality and latency",
                "qualityColor": "#FF9800"
            },
            "APTX": {
                "name": "aptX",
                "description": "Good quality • Low latency",
                "qualityColor": "#FF9800"
            },
            "AAC_ELD": {
                "name": "AAC-ELD",
                "description": "Low-delay AAC • Voice and video",
                "qualityColor": "#2196F3"
            },
            "AAC": {
                "name": "AAC",
                "description": "Balanced quality and battery",
                "qualityColor": "#2196F3"
            },
            "OPUS_05": {
                "name": "Opus",
                "description": "High quality • Modern Bluetooth LE audio",
                "qualityColor": "#4CAF50"
            },
            "OPUS_G": {
                "name": "Opus",
                "description": "High quality • Modern Bluetooth LE audio",
                "qualityColor": "#4CAF50"
            },
            "OPUS": {
                "name": "Opus",
                "description": "High quality • Efficient streaming",
                "qualityColor": "#4CAF50"
            },
            "LC3": {
                "name": "LC3",
                "description": "LE Audio • Efficient high quality",
                "qualityColor": "#4CAF50"
            },
            "LC3_SWB": {
                "name": "LC3-SWB",
                "description": "Wideband speech • Hands-free calls",
                "qualityColor": "#9E9E9E"
            },
            "LC3_A127": {
                "name": "LC3",
                "description": "LE Audio speech • Hands-free calls",
                "qualityColor": "#9E9E9E"
            },
            "LC3PLUS_HR": {
                "name": "LC3plus HR",
                "description": "High resolution LE Audio",
                "qualityColor": "#4CAF50"
            },
            "SBC_XQ": {
                "name": "SBC-XQ",
                "description": "Enhanced SBC • Better compatibility",
                "qualityColor": "#2196F3"
            },
            "SBC": {
                "name": "SBC",
                "description": "Basic quality • Universal compatibility",
                "qualityColor": "#9E9E9E"
            },
            "MSBC": {
                "name": "mSBC",
                "description": "Modified SBC • Optimized for speech",
                "qualityColor": "#9E9E9E"
            },
            "CVSD": {
                "name": "CVSD",
                "description": "Basic speech codec • Legacy compatibility",
                "qualityColor": "#9E9E9E"
            },
            "G722": {
                "name": "G722",
                "description": "ASHA • Hearing aid audio",
                "qualityColor": "#9E9E9E"
            },
            "FASTSTREAM": {
                "name": "FastStream",
                "description": "Low latency SBC variant",
                "qualityColor": "#2196F3"
            }
        };
    }

    // Exact bluez5 media_codec descriptions, mapped to a display key. Longest
    // literal wins and a match must sit on a word boundary, so "LC3plus HR" is
    // not read as LC3 and "LC3-24kHz" is not LC3-SWB.
    function codecAliases() {
        return {
            "LHDC v5": "LHDC_V5",
            "LHDC v3": "LHDC_V3",
            "LDAC": "LDAC",
            "aptX HD": "APTX_HD",
            "aptX-LL mSBC": "APTX_LL",
            "aptX-LL": "APTX_LL",
            "aptX Adaptive": "APTX_ADAPTIVE",
            "aptX": "APTX",
            "AAC-ELD": "AAC_ELD",
            "AAC": "AAC",
            "Opus 05 5.1 Surround": "OPUS_05",
            "Opus 05 7.1 Surround": "OPUS_05",
            "Opus 05 Duplex Bidi channel": "OPUS_05",
            "Opus 05 Pro Audio": "OPUS_05",
            "Opus 05 Duplex": "OPUS_05",
            "Opus 05": "OPUS_05",
            "Opus": "OPUS_G",
            "LC3plus HR": "LC3PLUS_HR",
            "LC3-24kHz": "LC3_A127",
            "LC3-SWB": "LC3_SWB",
            "LC3": "LC3",
            "SBC-XQ": "SBC_XQ",
            "SBC": "SBC",
            "MSBC": "MSBC",
            "CVSD": "CVSD",
            "G722": "G722",
            "FastStream duplex SBC": "FASTSTREAM",
            "FastStream": "FASTSTREAM"
        };
    }

    function codecInfoFromDescription(description) {
        const text = String(description || "").toLowerCase();
        if (!text)
            return null;
        const aliases = codecAliases();
        let bestKey = "";
        let bestLiteral = "";
        let bestLength = 0;
        for (const literal in aliases) {
            if (literal.length <= bestLength)
                continue;
            const needle = literal.toLowerCase();
            const at = text.indexOf(needle);
            if (at === -1)
                continue;
            const before = at > 0 ? text[at - 1] : "";
            const after = text[at + needle.length] || "";
            if (/[a-z0-9]/.test(before) || /[a-z0-9]/.test(after))
                continue;
            bestKey = aliases[literal];
            bestLiteral = literal;
            bestLength = literal.length;
        }
        if (bestKey === "")
            return null;
        const info = Object.assign({}, getCodecInfo(bestKey));
        info.codec = bestLiteral;
        return info;
    }

    function codecLiteralFor(codecName) {
        const key = String(codecName || "").replace(/[-\s]+/g, "_").toUpperCase();
        const aliases = codecAliases();
        let literal = "";
        for (const alias in aliases) {
            if (aliases[alias] === key && (literal === "" || alias.length < literal.length))
                literal = alias;
        }
        return literal;
    }

    function getCodecInfo(codecName) {
        const codec = codecName.replace(/[-\s]+/g, "_").toUpperCase();
        const map = codecMap();
        return map[codec] || {
            "name": codecName,
            "description": "Unknown codec",
            "qualityColor": "#9E9E9E"
        };
    }

    function codecLabelFromProfile(profileName) {
        const name = String(profileName || "");
        const suffix = name.match(/^(?:a2dp-sink|a2dp-source|headset-head-unit|headset-audio-gateway)-(.+)$/);
        if (suffix)
            return suffix[1].replace(/-/g, "_").toUpperCase();
        if (/^(?:a2dp-sink|a2dp-source|headset-head-unit|headset-audio-gateway)$/.test(name))
            return name;
        return "";
    }

    function parseCodecLine(line) {
        const text = String(line || "").trim();
        if (!text.startsWith("CODEC\t"))
            return null;
        const parts = text.split("\t");
        if (parts.length < 5)
            return null;
        const profile = parts[2];
        const info = codecInfoFromDescription(parts[3]);
        // Keep an unrecognized codec selectable without showing a bare profile ID as its name.
        const label = info ? "" : codecLabelFromProfile(profile);
        if (!info && label === "")
            return null;
        const unknown = !info && label === profile;
        return {
            "name": info ? info.name : (unknown ? I18n.tr("Unknown") : label),
            "unknown": unknown,
            "profile": profile,
            "index": Number(parts[1]),
            "codec": info ? info.codec : "",
            "description": info ? info.description : "Unknown codec",
            "qualityColor": info ? info.qualityColor : "#9E9E9E",
            "current": parts[4] === "1"
        };
    }

    property var deviceCodecs: ({})
    property var codecQueryVersions: ({})

    function invalidateCodecQuery(deviceAddress) {
        if (!deviceAddress)
            return;
        const next = Object.assign({}, root.codecQueryVersions);
        next[deviceAddress] = (next[deviceAddress] || 0) + 1;
        root.codecQueryVersions = next;
    }

    function codecQueryIsCurrent(device, version, originatingAdapter) {
        return device?.connected && root.adapter === originatingAdapter && originatingAdapter?.devices?.values?.includes(device) && root.codecQueryVersions[device.address] === version;
    }

    function updateDeviceCodec(deviceAddress, codec) {
        if (!deviceAddress || !codec)
            return;
        const next = Object.assign({}, deviceCodecs);
        next[deviceAddress] = codec;
        deviceCodecs = next;
    }

    function codecCategory(codecName, profileName) {
        const profile = String(profileName || "").toLowerCase();
        const codec = String(codecName || "").replace(/[-\s]+/g, "_").toUpperCase();
        if (profile.includes("headset") || profile.includes("hfp") || profile.includes("hsp") || profile.includes("handsfree") || profile.includes("head-unit") || profile.includes("audio-gateway"))
            return "call";
        if (codec === "CVSD" || codec === "MSBC" || codec === "LC3_SWB" || codec === "LC3_A127")
            return "call";
        return "media";
    }

    function codecNameFromProfile(profileName) {
        if (!profileName)
            return "";
        const match = String(profileName).match(/codec\s+([^\)]+)/i);
        if (match)
            return getCodecInfo(match[1].trim()).name;
        const parts = String(profileName).split(/[-_]/);
        if (parts.length > 1) {
            const tail = parts.slice(1).join("_");
            const info = getCodecInfo(tail);
            if (info.description !== "Unknown codec")
                return info.name;
            const last = parts[parts.length - 1];
            const lastInfo = getCodecInfo(last);
            if (lastInfo.description !== "Unknown codec")
                return lastInfo.name;
        }
        const info = getCodecInfo(profileName);
        return info.description === "Unknown codec" ? "" : info.name;
    }

    function refreshDeviceCodec(device) {
        if (!device || !device.connected || !isAudioDevice(device))
            return;

        root.invalidateCodecQuery(device.address);
        const version = root.codecQueryVersions[device.address];
        const originatingAdapter = root.adapter;
        const stillCurrent = () => root.codecQueryIsCurrent(device, version, originatingAdapter);
        whenCodecBackendReady(() => {
            if (!stillCurrent())
                return;
            if (root.wpexecAvailable) {
                root.queryCardProfiles(device, (codecs, current, currentIndex) => {
                    if (!stillCurrent())
                        return;
                    if (current) {
                        root.updateDeviceCodec(device.address, current);
                        return;
                    }
                    const fallback = currentIndex >= 0 ? I18n.tr("Unknown") : "";
                    if (!root.dbusBridgeAvailable) {
                        if (fallback)
                            root.updateDeviceCodec(device.address, fallback);
                        return;
                    }
                    root.queryBluezCodecState(device, (bluezCodecs, bluezCurrent) => {
                        if (!stillCurrent())
                            return;
                        const resolved = bluezCurrent === "VENDOR" && fallback ? fallback : (bluezCurrent || fallback);
                        if (resolved)
                            root.updateDeviceCodec(device.address, resolved);
                    });
                });
                return;
            }

            if (!root.dbusBridgeAvailable)
                return;
            root.queryBluezCodecState(device, (codecs, current) => {
                if (stillCurrent() && current)
                    root.updateDeviceCodec(device.address, current);
            });
        });
    }

    function getAvailableCodecs(device, callback) {
        if (!device || !device.connected || !isAudioDevice(device)) {
            callback([], "");
            return;
        }

        whenCodecBackendReady(() => {
            if (!root.wpexecAvailable) {
                if (root.dbusBridgeAvailable) {
                    root.queryBluezCodecState(device, callback);
                    return;
                }
                callback([], "");
                return;
            }

            root.queryCardProfiles(device, (codecs, current, currentIndex) => {
                const fallback = current || (currentIndex >= 0 ? I18n.tr("Unknown") : "");
                if (!root.dbusBridgeAvailable || (codecs.length > 0 && (current || currentIndex < 0))) {
                    callback(codecs, fallback, currentIndex);
                    return;
                }
                root.queryBluezCodecState(device, (bluezCodecs, bluezCurrent) => {
                    const resolved = bluezCurrent === "VENDOR" && currentIndex >= 0 ? fallback : (bluezCurrent || fallback);
                    callback(codecs.length > 0 ? codecs : bluezCodecs, resolved, codecs.length > 0 ? currentIndex : -1);
                });
            });
        });
    }

    function switchCodec(device, profileName, callback, codecDisplayName, codecIndex, codecLiteral) {
        if (!device || !isAudioDevice(device)) {
            callback(false, "Invalid device");
            return;
        }

        whenCodecBackendReady(() => {
            if (!root.wpexecAvailable) {
                callback(false, I18n.tr("Codec switching is unavailable. WirePlumber wpexec was not found.", "bluetooth codec selector error, wpexec is a program name"));
                return;
            }

            const cardName = root.getCardName(device);
            const payload = {
                "mode": "set",
                "device": cardName,
                "target": profileName
            };
            if (codecIndex !== undefined && codecIndex !== null)
                payload.index = codecIndex;
            if (codecLiteral)
                payload.codec = codecLiteral;
            codecSwitchProcess.cardName = cardName;
            codecSwitchProcess.profile = profileName;
            codecSwitchProcess.deviceAddress = device.address || "";
            codecSwitchProcess.expectedCodec = codecDisplayName || root.codecNameFromProfile(profileName);
            codecSwitchProcess.callback = callback;
            codecSwitchProcess.command = ["wpexec", root.cardProfileScript, JSON.stringify(payload)];
            codecSwitchProcess.running = true;
        });
    }

    function queryCardProfiles(device, callback) {
        if (!device || !wpexecAvailable) {
            callback([], "");
            return;
        }

        const cardName = getCardName(device);
        codecListProcess.cardName = cardName;
        codecListProcess.callback = callback;
        codecListProcess.availableCodecs = [];
        codecListProcess.detectedCodec = "";
        codecListProcess.currentIndex = -1;
        codecListProcess.command = ["wpexec", cardProfileScript, JSON.stringify({
                "mode": "list",
                "device": cardName
            })];
        codecListProcess.running = true;
    }

    Process {
        id: detectWpexecProcess
        running: false
        command: ["sh", "-c", "command -v wpexec"]

        onExited: function (exitCode) {
            root.wpexecAvailable = (exitCode === 0);
            root.wpexecChecked = true;
            const actions = root.pendingCodecActions.slice();
            root.pendingCodecActions = [];
            actions.forEach(action => action());
        }
    }

    Process {
        id: codecListProcess

        property string cardName: ""
        property var callback: null
        property string detectedCodec: ""
        property int currentIndex: -1
        property var availableCodecs: []

        command: ["wpexec", root.cardProfileScript, "{}"]

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                const entry = root.parseCodecLine(data);
                if (!entry)
                    return;
                if (entry.current) {
                    codecListProcess.currentIndex = entry.index;
                    if (!entry.unknown)
                        codecListProcess.detectedCodec = entry.name;
                }
                if (!codecListProcess.availableCodecs.some(c => c.index === entry.index)) {
                    const next = codecListProcess.availableCodecs.slice();
                    next.push({
                        "name": entry.name,
                        "profile": entry.profile,
                        "index": entry.index,
                        "codec": entry.codec,
                        "description": entry.description,
                        "qualityColor": entry.qualityColor,
                        "category": root.codecCategory(entry.name, entry.profile)
                    });
                    codecListProcess.availableCodecs = next;
                }
            }
        }

        onExited: function (exitCode) {
            if (callback)
                callback(exitCode === 0 ? availableCodecs : [], exitCode === 0 ? detectedCodec : "", exitCode === 0 ? currentIndex : -1);
            detectedCodec = "";
            currentIndex = -1;
            availableCodecs = [];
            callback = null;
        }
    }

    Process {
        id: codecSwitchProcess

        property string cardName: ""
        property string profile: ""
        property string deviceAddress: ""
        property string expectedCodec: ""
        property var callback: null
        property bool sawOk: false

        command: ["wpexec", root.cardProfileScript, "{}"]

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                const line = data.trim();
                if (!line.startsWith("OK\t"))
                    return;
                codecSwitchProcess.sawOk = true;
                const appliedProfile = line.split("\t")[1] || "";
                if (appliedProfile)
                    codecSwitchProcess.expectedCodec = root.codecNameFromProfile(appliedProfile) || codecSwitchProcess.expectedCodec;
            }
        }

        onExited: function (exitCode) {
            const success = exitCode === 0 && sawOk;
            if (success && deviceAddress && expectedCodec) {
                root.invalidateCodecQuery(deviceAddress);
                root.updateDeviceCodec(deviceAddress, expectedCodec);
            }

            if (callback)
                callback(success, success ? I18n.tr("Codec switched successfully") : I18n.tr("Failed to switch codec"));

            sawOk = false;
            expectedCodec = "";
            deviceAddress = "";
            callback = null;
        }
    }

    // * Pairing agent.
    // Quickshell.Bluetooth has pair() but no agent, so a long-running `bluetoothctl
    // --agent KeyboardDisplay` is the default BlueZ agent. Its questions ("Request PIN
    // code", "Request passkey", "Request confirmation" + "Confirm passkey 123456",
    // "Request authorization", "Authorize service") open the pairing dialog
    // (pairingRequest); the answer is typed back on its stdin.

    signal pairingRequest(var data)
    signal pairingCanceled(string token)

    property var pairingDevice: null
    property bool agentRegistered: false
    property string _agentBuffer: ""
    property string _agentPending: ""
    property string _agentToken: ""
    property int _agentTokenCounter: 0

    Connections {
        target: root.pairingDevice
        ignoreUnknownSignals: true

        function onPairedChanged() {
            const d = root.pairingDevice;
            if (!d?.paired)
                return;
            root.pairingDevice = null;
            d.trusted = true;
            d.connect();
        }

        function onPairingChanged() {
            const d = root.pairingDevice;
            if (!d || d.pairing || d.paired)
                return;
            root.pairingDevice = null;
            ToastService.showError(I18n.tr("Pairing didn't work"), d.name || d.address || "");
        }
    }

    Process {
        id: pairingAgent
        running: root.available
        stdinEnabled: true
        command: ["bluetoothctl", "--agent", "KeyboardDisplay"]
        stdout: SplitParser {
            splitMarker: ""
            onRead: data => root._agentRead(data)
        }
        onRunningChanged: if (!running) {
            root.agentRegistered = false;
            root._agentBuffer = "";
            agentRestart.restart();
        }
    }

    Timer {
        id: agentRestart
        interval: 10000
        onTriggered: if (!pairingAgent.running && root.available)
            pairingAgent.running = true
    }

    function _agentName() {
        const d = pairingDevice;
        return d ? (d.name || d.deviceName || d.address || "") : "";
    }

    function _agentRead(data) {
        // Readline colours and redraws its prompt; keep plain text only.
        const text = (_agentBuffer + data).replace(/\x1b\[[0-9;?]*[A-Za-z]/g, "").replace(/[\x01\x02\r]/g, "\n");
        const lines = text.split("\n");
        _agentBuffer = lines.pop();
        if (_agentBuffer.length > 4096)
            _agentBuffer = "";
        for (const line of lines)
            _agentLine(line, false);
        // Questions end in ": " with no newline: handle the unfinished line too.
        if (/(\(yes\/no\)|PIN code|passkey[^:]*):\s*$/i.test(_agentBuffer)) {
            _agentLine(_agentBuffer, true);
            _agentBuffer = "";
        }
    }

    property string _agentLastAsk: ""

    function _newAgentRequest(type, extra) {
        // Readline redraws an open question when other output arrives: ask once.
        const ask = type + JSON.stringify(extra || {});
        if (_agentPending === type && _agentLastAsk === ask)
            return;
        _agentLastAsk = ask;
        _agentTokenCounter++;
        _agentToken = "agent-" + _agentTokenCounter;
        _agentPending = type;
        const data = Object.assign({
            token: _agentToken,
            requestType: type,
            deviceName: _agentName()
        }, extra || {});
        pairingRequest(data);
    }

    function _agentLine(raw, prompt) {
        const line = raw.replace(/^.*\[agent\]\s*/, "").trim();
        if (!line)
            return;
        if (line.includes("Agent registered") || line.includes("Default agent request successful")) {
            agentRegistered = true;
            return;
        }
        if (line.includes("Agent unregistered") || line.includes("Agent released") || line.includes("Waiting to connect to bluetoothd")) {
            agentRegistered = false;
            return;
        }
        if (line.includes("Request canceled")) {
            const t = _agentToken;
            _agentPending = "";
            _agentToken = "";
            if (t)
                pairingCanceled(t);
            return;
        }
        let m;
        if ((m = line.match(/Confirm passkey (\d{1,6})/))) {
            _newAgentRequest("confirm", { passkey: parseInt(m[1]) });
        } else if (/Enter PIN code/i.test(line)) {
            _newAgentRequest("pin");
        } else if (/Enter passkey/i.test(line)) {
            _newAgentRequest("passkey");
        } else if (/Accept pairing/i.test(line)) {
            _newAgentRequest("authorize");
        } else if ((m = line.match(/Authorize service (\S+)/))) {
            // A paired device reconnecting a profile (audio, input): let it.
            if (pairedDevices.length > 0 && !pairingDevice && prompt) {
                pairingAgent.write("yes\n");
                return;
            }
            _newAgentRequest("authorize");
        } else if ((m = line.match(/^Passkey:\s*(\d{1,6})/)) || (m = line.match(/^PIN code:\s*(\d+)/))) {
            _newAgentRequest("display-passkey", { passkey: parseInt(m[1]) });
            _agentPending = "";
        }
    }

    function submitPairing(token, secrets) {
        if (!token || token !== _agentToken || !_agentPending)
            return;
        const type = _agentPending;
        _agentPending = "";
        _agentToken = "";
        let answer = "yes";
        if (type === "pin")
            answer = String(secrets?.pin ?? "");
        else if (type === "passkey")
            answer = String(parseInt(secrets?.passkey ?? "0") || 0);
        pairingAgent.write(answer + "\n");
    }

    function cancelPairing(token) {
        if (!token || token !== _agentToken)
            return;
        const type = _agentPending;
        _agentPending = "";
        _agentToken = "";
        if (type)
            pairingAgent.write((type === "pin" || type === "passkey" ? "" : "no") + "\n");
        if (pairingDevice?.pairing)
            pairingDevice.cancelPair();
    }
}
