.pragma library

// Pure helpers for NetworkService: the nmcli state script and the parsing of its output
// into the state NetworkService keeps (the shape the dms backend used to send). Tested in
// Node by tests/network.mjs.

// One `sh` run that prints everything NetworkService shows, section by section. Exits 3
// when NetworkManager isn't running (or nmcli is missing).
var STATE_SCRIPT = [
    "export LC_ALL=C",
    "command -v nmcli >/dev/null 2>&1 || exit 3",
    "[ \"$(nmcli -t -f RUNNING general 2>/dev/null)\" = running ] || exit 3",
    "echo @@radio; nmcli -t -e yes -f WIFI-HW,WIFI,WWAN-HW,WWAN radio",
    "echo @@dev; nmcli -t -e yes -f DEVICE,TYPE,STATE,CONNECTION,CON-UUID device status",
    "echo @@show; nmcli -t -e no -f GENERAL.DEVICE,GENERAL.TYPE,GENERAL.HWADDR,GENERAL.DRIVER,IP4.ADDRESS,CAPABILITIES.SPEED,WIFI-PROPERTIES.AP device show",
    "echo @@con; nmcli -t -e yes -f NAME,UUID,TYPE,DEVICE,ACTIVE,AUTOCONNECT,STATE connection show",
    "echo @@wifi; nmcli -t -e yes -f IN-USE,BSSID,SSID,MODE,CHAN,FREQ,RATE,SIGNAL,SECURITY,DEVICE device wifi list --rescan no",
    "echo @@prof; u=$(nmcli -t -f UUID,TYPE connection show | awk -F: '$2==\"802-11-wireless\"||$2==\"vpn\"||$2==\"wireguard\"{print $1}')",
    "[ -n \"$u\" ] && nmcli -t -e no -f connection.uuid,connection.interface-name,802-11-wireless.ssid,802-11-wireless.mode,802-11-wireless.band,802-11-wireless-security.key-mgmt,vpn.service-type connection show $u",
    "exit 0"
].join("\n");

// Split one `nmcli -t -e yes` line on its unescaped colons ("\:" is a colon in a value,
// "\\" a backslash).
function splitTerse(line) {
    const out = [];
    let cur = "";
    for (let i = 0; i < line.length; i++) {
        const c = line[i];
        if (c === "\\" && i + 1 < line.length) {
            cur += line[++i];
        } else if (c === ":") {
            out.push(cur);
            cur = "";
        } else {
            cur += c;
        }
    }
    out.push(cur);
    return out;
}

// "KEY:value" (multiline mode, -e no): split at the first colon only.
function splitKey(line) {
    const i = line.indexOf(":");
    return i < 0 ? [line, ""] : [line.slice(0, i), line.slice(i + 1)];
}

function sections(text) {
    const out = {};
    let name = "";
    for (const line of String(text || "").split("\n")) {
        const m = /^@@(\w+)$/.exec(line);
        if (m) {
            name = m[1];
            out[name] = [];
        } else if (name) {
            out[name].push(line);
        }
    }
    return out;
}

// Records of the multiline output: a new record starts at each `first` key.
function records(lines, first) {
    const out = [];
    let cur = null;
    for (const line of lines || []) {
        if (!line.trim())
            continue;
        const kv = splitKey(line);
        const key = kv[0].replace(/\[\d+\]$/, "");
        if (key === first) {
            cur = {};
            out.push(cur);
        }
        if (cur && cur[key] === undefined)
            cur[key] = kv[1];
    }
    return out;
}

// nmcli's device state ("connected", "connecting (getting IP configuration)"...) as the
// NetworkManager state names the UI uses.
function deviceState(s) {
    s = String(s || "");
    if (s.startsWith("connected"))
        return "activated";
    if (s.startsWith("connecting"))
        return "activating";
    if (s.startsWith("deactivating"))
        return "deactivating";
    return s.split(" ")[0] || "unknown";
}

function freqBand(freq) {
    return freq >= 5925 ? "6 GHz" : freq >= 4900 ? "5 GHz" : "2.4 GHz";
}

function securityInfo(sec) {
    sec = String(sec || "").trim();
    const secured = sec !== "" && sec !== "--";
    return {
        security: secured ? sec : "",
        secured: secured,
        enterprise: /802\.1X/i.test(sec)
    };
}

// Key management to create a profile with, from the scan's SECURITY column.
function keyMgmtFor(sec) {
    sec = String(sec || "");
    if (!sec || sec === "--")
        return "";
    if (/802\.1X/i.test(sec))
        return "wpa-eap";
    if (/WPA3/.test(sec) && !/WPA[12]/.test(sec))
        return "sae";
    if (/WPA/.test(sec))
        return "wpa-psk";
    if (/WEP/.test(sec))
        return "wep";
    if (/OWE/.test(sec))
        return "owe";
    return "wpa-psk";
}

function ipOf(addr) {
    return String(addr || "").split("/")[0];
}

function parseState(text) {
    const sec = sections(text);
    const st = {
        backend: "networkmanager",
        wifiEnabled: true, wifiHardwareEnabled: true, cellularEnabled: true, cellularHardwareEnabled: true,
        wifiDevices: [], ethernetDevices: [], cellularDevices: [],
        wiredConnections: [], cellularConnections: [],
        wifiNetworks: [], savedWifiNetworks: [], accessPoints: [],
        vpnProfiles: [], vpnActive: [],
        hotspotProfiles: []
    };

    const radio = splitTerse((sec.radio || [])[0] || "");
    if (radio.length >= 4) {
        st.wifiHardwareEnabled = radio[0] !== "disabled";
        st.wifiEnabled = radio[1] === "enabled";
        st.cellularHardwareEnabled = radio[2] !== "disabled";
        st.cellularEnabled = radio[3] === "enabled";
    }

    const details = {};
    for (const r of records(sec.show, "GENERAL.DEVICE"))
        details[r["GENERAL.DEVICE"]] = r;

    const profiles = {};
    for (const r of records(sec.prof, "connection.uuid"))
        profiles[r["connection.uuid"]] = r;

    const cons = [];
    for (const line of sec.con || []) {
        if (!line)
            continue;
        const f = splitTerse(line);
        if (f.length < 7)
            continue;
        cons.push({ name: f[0], uuid: f[1], type: f[2], device: f[3], active: f[4] === "yes", autoconnect: f[5] === "yes", state: f[6] });
    }
    const conByUuid = {};
    for (const c of cons)
        conByUuid[c.uuid] = c;

    // Devices.
    for (const line of sec.dev || []) {
        if (!line)
            continue;
        const f = splitTerse(line);
        if (f.length < 5)
            continue;
        const name = f[0], type = f[1], state = deviceState(f[2]), uuid = f[4];
        const d = details[name] || {};
        const speed = parseInt(d["CAPABILITIES.SPEED"]) || 0;
        const dev = {
            name: name,
            state: state,
            connected: state === "activated",
            ip: ipOf(d["IP4.ADDRESS"]),
            hwAddress: d["GENERAL.HWADDR"] || "",
            driver: d["GENERAL.DRIVER"] || "",
            connection: f[3],
            connectionUuid: uuid
        };
        if (type === "wifi") {
            dev.apCapable = d["WIFI-PROPERTIES.AP"] === "yes";
            st.wifiDevices.push(dev);
        } else if (type === "ethernet") {
            dev.speed = speed;
            st.ethernetDevices.push(dev);
        } else if (type === "gsm" || type === "cdma") {
            st.cellularDevices.push(dev);
        }
    }

    // Saved profiles.
    const savedBySsid = {};
    for (const c of cons) {
        if (c.type === "802-3-ethernet") {
            st.wiredConnections.push({ id: c.name, name: c.name, uuid: c.uuid, isActive: c.active, device: c.device, autoconnect: c.autoconnect });
        } else if (c.type === "gsm" || c.type === "cdma") {
            st.cellularConnections.push({ id: c.name, name: c.name, uuid: c.uuid, isActive: c.active, device: c.device, autoconnect: c.autoconnect });
        } else if (c.type === "802-11-wireless") {
            const p = profiles[c.uuid] || {};
            const ssid = p["802-11-wireless.ssid"] || c.name;
            if (p["802-11-wireless.mode"] === "ap") {
                st.hotspotProfiles.push({
                    uuid: c.uuid, name: c.name, ssid: ssid, active: c.active, state: c.state, device: c.device || p["connection.interface-name"] || "",
                    band: p["802-11-wireless.band"] || "", secured: !!p["802-11-wireless-security.key-mgmt"]
                });
                continue;
            }
            const keyMgmt = p["802-11-wireless-security.key-mgmt"] || "";
            if (!savedBySsid[ssid])
                savedBySsid[ssid] = { ssid: ssid, uuid: c.uuid, uuids: [], saved: true, autoconnect: c.autoconnect, secured: keyMgmt !== "", enterprise: keyMgmt === "wpa-eap" || keyMgmt === "ieee8021x", connected: false, outOfRange: true, signal: 0 };
            const s = savedBySsid[ssid];
            s.uuids.push(c.uuid);
            if (c.active) {
                s.uuid = c.uuid;
                s.connected = c.state === "activated";
            }
        } else if (c.type === "vpn" || c.type === "wireguard") {
            const p = profiles[c.uuid] || {};
            const profile = { uuid: c.uuid, name: c.name, type: c.type, serviceType: c.type === "wireguard" ? "" : (p["vpn.service-type"] || ""), autoconnect: c.autoconnect };
            st.vpnProfiles.push(profile);
            if (c.active)
                st.vpnActive.push({ uuid: c.uuid, name: c.name, type: c.type, serviceType: profile.serviceType, state: c.state || "activated", device: c.device });
        }
    }

    // Scan results: one entry per name, its strongest access point.
    const bySsid = {};
    const order = [];
    for (const line of sec.wifi || []) {
        if (!line)
            continue;
        const f = splitTerse(line);
        if (f.length < 10)
            continue;
        const freq = parseInt(f[5]) || 0;
        const ap = Object.assign({
            inUse: f[0] === "*",
            bssid: f[1],
            ssid: f[2],
            mode: f[3],
            channel: parseInt(f[4]) || 0,
            frequency: freq,
            rate: parseInt(f[6]) || 0,
            signal: parseInt(f[7]) || 0,
            device: f[9]
        }, securityInfo(f[8]));
        ap.saved = !!savedBySsid[ap.ssid];
        ap.connected = ap.inUse;
        st.accessPoints.push(ap);
        if (!ap.ssid)
            continue;
        const prev = bySsid[ap.ssid];
        if (!prev) {
            bySsid[ap.ssid] = ap;
            order.push(ap.ssid);
        } else {
            const connected = prev.connected || ap.connected;
            if (ap.signal > prev.signal || (ap.inUse && !prev.inUse))
                bySsid[ap.ssid] = ap;
            bySsid[ap.ssid] = Object.assign({}, bySsid[ap.ssid], { connected: connected });
        }
    }
    for (const ssid of order) {
        const ap = bySsid[ssid];
        const saved = savedBySsid[ssid];
        st.wifiNetworks.push({
            ssid: ssid, bssid: ap.bssid, signal: ap.signal, secured: ap.secured, enterprise: ap.enterprise || !!(saved && saved.enterprise),
            security: ap.security, saved: !!saved, connected: ap.connected, frequency: ap.frequency, band: freqBand(ap.frequency),
            channel: ap.channel, rate: ap.rate, mode: ap.mode, device: ap.device, autoconnect: saved ? saved.autoconnect : false
        });
        if (saved) {
            saved.outOfRange = false;
            saved.signal = ap.signal;
            saved.secured = saved.secured || ap.secured;
        }
    }
    st.savedWifiNetworks = Object.keys(savedBySsid).map(k => savedBySsid[k]);

    // The connection on each kind of device.
    const wifiDev = st.wifiDevices.find(d => d.connected) || st.wifiDevices.find(d => d.state === "activating") || st.wifiDevices[0];
    if (wifiDev) {
        st.wifiDevice = wifiDev.name;
        st.wifiConnected = wifiDev.connected && !(st.hotspotProfiles.some(h => h.uuid === wifiDev.connectionUuid));
        st.wifiIP = wifiDev.ip;
        st.wifiConnectionUuid = st.wifiConnected ? wifiDev.connectionUuid : "";
        const p = profiles[wifiDev.connectionUuid] || {};
        st.wifiSSID = st.wifiConnected ? (p["802-11-wireless.ssid"] || wifiDev.connection) : "";
        const ap = st.accessPoints.find(a => a.inUse && a.device === wifiDev.name);
        st.wifiSignal = ap ? ap.signal : 0;
        st.activeBssid = ap ? ap.bssid : "";
    }
    const eth = st.ethernetDevices.find(d => d.connected);
    st.ethernetConnected = !!eth;
    st.ethernetDevice = eth ? eth.name : (st.ethernetDevices[0] ? st.ethernetDevices[0].name : "");
    st.ethernetIP = eth ? eth.ip : "";
    st.ethernetConnectionUuid = eth ? eth.connectionUuid : "";
    const cell = st.cellularDevices.find(d => d.connected);
    st.cellularConnected = !!cell;
    st.cellularDevice = cell ? cell.name : (st.cellularDevices[0] ? st.cellularDevices[0].name : "");
    st.cellularIP = cell ? cell.ip : "";
    st.cellularConnectionUuid = cell ? cell.connectionUuid : "";

    st.networkStatus = st.ethernetConnected ? "ethernet" : st.wifiConnected ? "wifi" : st.cellularConnected ? "cellular" : st.vpnActive.length ? "vpn" : "disconnected";
    st.primaryConnection = st.ethernetConnected ? eth.connection : st.wifiConnected ? st.wifiSSID : st.cellularConnected ? cell.connection : "";

    // Hotspot: a saved access-point profile.
    const hs = st.hotspotProfiles.find(h => h.active) || st.hotspotProfiles[0];
    st.hotspotSupported = st.wifiDevices.some(d => d.apCapable);
    st.hotspotAvailable = st.hotspotSupported && st.wifiEnabled;
    st.hotspotConfigured = !!hs;
    st.hotspotEnabled = !!(hs && hs.active && hs.state === "activated");
    st.hotspotActivating = !!(hs && hs.active && hs.state === "activating");
    st.hotspotSecured = !!(hs && hs.secured);
    st.hotspotSSID = hs ? hs.ssid : "";
    st.hotspotDevice = hs ? hs.device : "";
    st.hotspotBand = hs ? (hs.band === "a" ? "5" : hs.band === "bg" ? "2.4" : "") : "";
    st.hotspotUuid = hs ? hs.uuid : "";
    return st;
}

// What a failed nmcli activation said, as a short code.
function failureKind(output) {
    const s = String(output || "");
    if (/Secrets were required|no secrets|802\.1X supplicant|supplicant-timeout|wrong password|psk: property is invalid|invalid passphrase|key-mgmt/i.test(s))
        return "secrets";
    if (/No network with SSID|not found|No suitable device/i.test(s))
        return "not-found";
    if (/dnsmasq|ip-config-unavailable|IP configuration could not be reserved/i.test(s))
        return "ip-config";
    if (/canceled|cancelled/i.test(s))
        return "user-canceled";
    return "failed";
}

// The readable part of an nmcli error ("Error: Connection activation failed: ...").
function errorText(output) {
    const lines = String(output || "").split("\n").map(l => l.trim()).filter(l => l);
    const err = lines.find(l => l.startsWith("Error:")) || lines[lines.length - 1] || "";
    return err.replace(/^Error:\s*/, "").replace(/^Connection activation failed:\s*/, "").replace(/\s*Hint:.*$/, "");
}

// "Connection 'name' (uuid) successfully added."
function addedUuid(output) {
    const m = /\(([0-9a-f-]{36})\) successfully added/.exec(String(output || ""));
    return m ? m[1] : "";
}
function addedName(output) {
    const m = /Connection '(.*)' \([0-9a-f-]{36}\) successfully added/.exec(String(output || ""));
    return m ? m[1] : "";
}

// vpn.data "key1 = value1, key2 = value2" as an object.
function parseVpnData(s) {
    const out = {};
    for (const part of String(s || "").split(/,\s*(?=[\w.-]+\s*=)/)) {
        const i = part.indexOf("=");
        if (i < 0)
            continue;
        const k = part.slice(0, i).trim();
        if (k)
            out[k] = part.slice(i + 1).trim();
    }
    return out;
}

// `nmcli -t -e no -f ... device show DEV` as the wired info NetworkService formats.
function parseDeviceInfo(text) {
    const r = records(String(text || "").split("\n"), "GENERAL.DEVICE")[0] || {};
    const all = key => String(text || "").split("\n").map(splitKey).filter(kv => kv[0].replace(/\[\d+\]$/, "") === key && kv[1]).map(kv => kv[1]);
    return {
        iface: r["GENERAL.DEVICE"] || "",
        driver: r["GENERAL.DRIVER"] || "",
        hwAddr: r["GENERAL.HWADDR"] || "",
        speed: parseInt(r["CAPABILITIES.SPEED"]) || 0,
        IPv4s: { ips: all("IP4.ADDRESS"), gateway: r["IP4.GATEWAY"] || "", dns: all("IP4.DNS").join(", ") },
        IPv6s: { ips: all("IP6.ADDRESS"), gateway: r["IP6.GATEWAY"] || "", dns: all("IP6.DNS").join(", ") }
    };
}

// /usr/lib/NetworkManager/VPN/*.name files ("[VPN Connection]\nname=openvpn\nservice=...").
var VPN_EXTENSIONS = {
    "org.freedesktop.NetworkManager.openvpn": [".ovpn", ".conf"],
    "org.freedesktop.NetworkManager.vpnc": [".pcf"],
    "org.freedesktop.NetworkManager.strongswan": [".conf"],
    "org.freedesktop.NetworkManager.libreswan": [".conf"],
    "org.freedesktop.NetworkManager.l2tp": [".conf"],
    "org.freedesktop.NetworkManager.fortisslvpn": [".conf"]
};
function parseVpnPlugins(text) {
    const out = [{ name: "WireGuard", serviceType: "wireguard", importType: "wireguard", fileExtensions: [".conf"] }];
    for (const block of String(text || "").split(/^@@file.*$/m)) {
        const name = (/^name=(.*)$/m.exec(block) || [])[1];
        const service = (/^service=(.*)$/m.exec(block) || [])[1];
        if (!name || !service)
            continue;
        out.push({ name: name.trim(), serviceType: service.trim(), importType: name.trim(), fileExtensions: VPN_EXTENSIONS[service.trim()] || [] });
    }
    return out;
}

// Which `nmcli connection import type` a VPN file needs, from its name and first bytes.
function importTypeFor(path, head, plugins) {
    const lower = String(path || "").toLowerCase();
    const has = t => (plugins || []).some(p => p.importType === t);
    if (/^\s*\[Interface\]/m.test(head || ""))
        return "wireguard";
    if (lower.endsWith(".ovpn") || /^\s*(client|remote|dev tun|dev tap)\b/m.test(head || ""))
        return "openvpn";
    if (lower.endsWith(".pcf"))
        return "vpnc";
    if (/^\s*(host|port|username|trusted-cert)\s*=/m.test(head || "") && has("fortisslvpn"))
        return "fortisslvpn";
    if (lower.endsWith(".conf"))
        return has("openvpn") ? "openvpn" : "wireguard";
    return has("openvpn") ? "openvpn" : "wireguard";
}

// A WIFI: QR code payload for a network (escaping \ ; , : ").
function wifiQrPayload(ssid, password, keyMgmt) {
    const esc = s => String(s || "").replace(/([\\;,:"])/g, "\\$1");
    const type = !keyMgmt ? "nopass" : keyMgmt === "none" ? "WEP" : keyMgmt === "sae" ? "SAE" : "WPA";
    return "WIFI:T:" + type + ";S:" + esc(ssid) + ";" + (type === "nopass" ? "" : "P:" + esc(password) + ";") + ";";
}
