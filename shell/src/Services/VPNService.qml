pragma Singleton
pragma ComponentBehavior: Bound

// VPN profiles' configuration through nmcli: the plugins NetworkManager has
// (/usr/lib/NetworkManager/VPN/*.name, plus WireGuard, which is built in), importing a
// file, a profile's options and sign-in, deleting. Connecting and the state live in
// NetworkService.

import QtQuick
import Quickshell
import qs.Common
import qs.Services
import "NetworkManager.js" as NM

Singleton {
    id: root
    readonly property var log: Log.scoped("VPNService")

    readonly property bool available: NetworkService.vpnAvailable

    property var plugins: []
    property var allExtensions: []
    property bool importing: false
    property string importError: ""

    property var editConfig: null
    property bool configLoading: false

    property bool pluginsLoading: false

    signal importComplete(string uuid, string name)
    signal configLoaded(var config)
    signal configUpdated
    signal credentialsSet(string uuid)
    signal vpnDeleted(string uuid)

    Component.onCompleted: {
        if (available)
            fetchPlugins();
    }

    Connections {
        target: NetworkService
        function onVpnAvailableChanged() {
            if (NetworkService.vpnAvailable && root.plugins.length === 0)
                root.fetchPlugins();
        }
    }

    function fetchPlugins() {
        if (pluginsLoading)
            return;
        pluginsLoading = true;
        NetworkService.run('for f in /usr/lib/NetworkManager/VPN/*.name /etc/NetworkManager/VPN/*.name; do [ -f "$f" ] && { echo "@@file $f"; cat "$f"; }; done; exit 0', [], out => {
            pluginsLoading = false;
            plugins = NM.parseVpnPlugins(out);
            const extSet = new Set();
            for (const plugin of plugins)
                for (const ext of plugin.fileExtensions || [])
                    extSet.add(ext);
            allExtensions = Array.from(extSet);
        });
    }

    function importVpn(filePath, name = "") {
        if (!available || importing || !filePath)
            return;
        importing = true;
        importError = "";
        const fail = message => {
            importing = false;
            importError = message || "Import failed";
            ToastService.showError(I18n.tr("Failed to import VPN"), importError);
        };
        NetworkService.run('head -c 4096 -- "$1"', [filePath], (head, code) => {
            if (code !== 0) {
                fail(I18n.tr("Couldn't read the file"));
                return;
            }
            const type = NM.importTypeFor(filePath, head, plugins);
            NetworkService.nmcli(["connection", "import", "type", type, "file", filePath], (out, code2) => {
                if (code2 !== 0) {
                    fail(NM.errorText(out) + (type !== "wireguard" && !plugins.some(p => p.importType === type) ? " (" + I18n.tr("install networkmanager-%1").arg(type) + ")" : ""));
                    return;
                }
                const uuid = NM.addedUuid(out);
                const finish = finalName => {
                    importing = false;
                    ToastService.showInfo(I18n.tr("VPN imported: %1", "toast after importing a vpn profile, %1 is its name").arg(finalName));
                    NetworkService.refreshVpnProfiles();
                    importComplete(uuid, finalName);
                };
                if (name && uuid)
                    NetworkService.nmcli(["connection", "modify", uuid, "connection.id", name], () => finish(name));
                else
                    finish(NM.addedName(out));
            });
        });
    }

    function getConfig(uuidOrName) {
        if (!available)
            return;
        configLoading = true;
        editConfig = null;
        NetworkService.run('exec 2>&1; LC_ALL=C exec nmcli -t -e no -f connection.id,connection.uuid,connection.type,connection.autoconnect,vpn.service-type,vpn.user-name,vpn.data connection show "$1"', [uuidOrName], (out, code) => {
            configLoading = false;
            if (code !== 0) {
                ToastService.showError(I18n.tr("Failed to load VPN config"), NM.errorText(out));
                return;
            }
            const v = {};
            for (const line of out.split("\n")) {
                const i = line.indexOf(":");
                if (i > 0)
                    v[line.slice(0, i)] = line.slice(i + 1);
            }
            const data = NM.parseVpnData(v["vpn.data"]);
            const config = {
                uuid: v["connection.uuid"] || uuidOrName,
                name: v["connection.id"] || "",
                type: v["connection.type"] || "",
                autoconnect: v["connection.autoconnect"] === "yes",
                serviceType: v["vpn.service-type"] || "",
                username: data.username || data.user || v["vpn.user-name"] || "",
                data: data
            };
            editConfig = config;
            configLoaded(config);
        });
    }

    function updateConfig(uuid, updates) {
        if (!available)
            return;
        const args = ["connection", "modify", uuid];
        if (updates.name !== undefined)
            args.push("connection.id", updates.name);
        if (updates.autoconnect !== undefined)
            args.push("connection.autoconnect", updates.autoconnect ? "yes" : "no");
        if (updates.data !== undefined)
            for (const k in updates.data)
                args.push("+vpn.data", k + "=" + updates.data[k]);
        if (args.length === 3)
            return;
        NetworkService.nmcli(args, (out, code) => {
            if (code !== 0) {
                ToastService.showError(I18n.tr("Failed to update VPN"), NM.errorText(out));
                return;
            }
            ToastService.showInfo(I18n.tr("VPN configuration updated"));
            NetworkService.refreshVpnProfiles();
            getConfig(uuid);
            configUpdated();
        });
    }

    // The user name goes in vpn.data (openvpn and most plugins read "username"); the
    // password is stored in the profile (system-owned: there's no secret agent to ask).
    function setCredentials(uuid, username, password, save = true) {
        if (!available)
            return;
        const args = ["connection", "modify", uuid];
        if (username)
            args.push("+vpn.data", "username=" + username);
        if (password)
            args.push("+vpn.data", "password-flags=" + (save ? "0" : "2"), "vpn.secrets", "password=@SECRET@");
        if (args.length === 3)
            return;
        NetworkService.nmcli(args, (out, code) => {
            if (code !== 0) {
                ToastService.showError(I18n.tr("Failed to save VPN credentials"), NM.errorText(out));
                return;
            }
            ToastService.showInfo(I18n.tr("VPN credentials saved"));
            credentialsSet(uuid);
        }, { NM_SECRET: password || "" });
    }

    function deleteVpn(uuidOrName) {
        if (!available)
            return;
        NetworkService.nmcli(["connection", "delete", uuidOrName], (out, code) => {
            if (code !== 0) {
                ToastService.showError(I18n.tr("Failed to delete VPN"), NM.errorText(out));
                return;
            }
            ToastService.showInfo(I18n.tr("VPN deleted"));
            NetworkService.refreshVpnProfiles();
            vpnDeleted(uuidOrName);
        });
    }

    function getFileFilter() {
        // openfortivpn configs are conventionally extensionless, so the browser
        // has to offer every file; the import sniffs the contents.
        if (allExtensions.length === 0)
            return ["*.ovpn", "*.conf", "*"];
        return allExtensions.map(e => "*" + e).concat(["*"]);
    }

    function getExtensionsForPlugin(serviceType) {
        const plugin = plugins.find(p => p.serviceType === serviceType);
        if (!plugin)
            return ["*.conf"];
        return (plugin.fileExtensions.length ? plugin.fileExtensions : [".conf"]).map(e => "*" + e);
    }

    function getPluginName(serviceType) {
        if (!serviceType)
            return "VPN";
        const svc = serviceType.toLowerCase();
        if (svc.includes("openvpn"))
            return "OpenVPN";
        if (svc.includes("wireguard"))
            return "WireGuard";
        if (svc.includes("openconnect"))
            return "OpenConnect";
        if (svc.includes("fortissl") || svc.includes("forti"))
            return "Fortinet";
        if (svc.includes("strongswan"))
            return "IPsec (strongSwan)";
        if (svc.includes("libreswan"))
            return "IPsec (Libreswan)";
        if (svc.includes("l2tp"))
            return "L2TP/IPsec";
        if (svc.includes("pptp"))
            return "PPTP";
        if (svc.includes("vpnc"))
            return "Cisco (vpnc)";
        if (svc.includes("sstp"))
            return "SSTP";
        const plugin = plugins.find(p => p.serviceType === serviceType);
        if (plugin)
            return plugin.name;
        const parts = serviceType.split('.');
        return parts[parts.length - 1] || "VPN";
    }

    function getVpnTypeFromProfile(profile) {
        if (!profile)
            return "VPN";
        if (profile.typeLabel)
            return profile.typeLabel;
        if (profile.type === "wireguard")
            return "WireGuard";
        return getPluginName(profile.serviceType);
    }
}
