// Asks for what a network needs: a Wi-Fi password, a hidden network's name and password,
// a work network's (802.1X) sign-in, a VPN's secrets, or trust in a VPN's certificate.
// Replaces Modals/WifiPasswordModal; PopoutService.wifiPasswordModal is this, with the same
// calls: show(ssid), showHidden(), showFromPrompt(...) (an activation that needs secrets,
// from NetworkService), hide(), shouldBeVisible.
import QtQuick
import Quickshell
import qs.Services
import "views"

Scope {
    id: root

    readonly property bool shouldBeVisible: win.shown
    property string ssid: ""
    property bool hidden: false
    property bool enterprise: false
    property bool prompt: false
    property string token: ""
    property string reason: ""
    property string setting: ""
    property bool vpn: false
    property var fieldsInfo: []
    property var hints: []
    property string eap: "peap"

    readonly property bool certificate: reason === "server-certificate" || reason === "server-certificate-changed"
    readonly property string vpnMessage: {
        const h = hints.find(x => typeof x === "string" && x.startsWith("x-vpn-message:"));
        return h ? h.slice("x-vpn-message:".length) : "";
    }
    readonly property bool challenge: hints.some(h => typeof h === "string" && h.startsWith("x-dynamic-challenge"))

    function labelFor(name) {
        switch (name) {
        case "username": case "identity": return "User name";
        case "password": case "psk": return "Password";
        case "cert-pass": case "certpass": return "Certificate password";
        case "private-key-password": return "Private key password";
        case "pin": case "key_pass": return "PIN";
        case "anonymous-identity": return "Anonymous identity";
        }
        return name.charAt(0).toUpperCase() + name.slice(1).replace(/-/g, " ");
    }

    readonly property var form: {
        const wrong = reason === "wrong-password" ? "That password didn't work. Try again." : "";
        if (certificate)
            return {
                icon: "gpp_maybe", title: "Trust this VPN server?", subtitle: ssid,
                warning: { text: reason === "server-certificate-changed"
                               ? "The server's certificate changed since you last trusted it. Only go on if you know the new fingerprint."
                               : "Only go on if you know this certificate fingerprint.",
                           detail: hints[0] || "", error: reason === "server-certificate-changed" },
                action: "Trust", required: []
            };
        if (fieldsInfo.length > 0)
            return {
                icon: vpn ? "vpn_key" : "lock", title: vpn ? "Sign in to " + ssid : "Sign in to " + ssid,
                subtitle: vpnMessage || (reason === "pkcs11" ? "Your smart card's PIN" : ""),
                fields: fieldsInfo.map(f => ({ key: f.name, label: labelFor(f.name), secret: !!f.isSecret })),
                toggles: reason === "pkcs11" || challenge ? [] : [{ key: "save", label: "Remember" }],
                required: fieldsInfo.filter(f => f.isSecret).map(f => f.name),
                action: "Connect", error: wrong
            };
        if (vpn)
            return {
                icon: "vpn_key", title: "Connect to " + ssid, subtitle: vpnMessage,
                fields: [{ key: "password", label: "Password", secret: true }],
                toggles: [{ key: "save", label: "Remember" }],
                required: ["password"], action: "Connect", error: wrong
            };
        const fields = [];
        if (hidden)
            fields.push({ key: "ssid", label: "Network name" });
        if (enterprise)
            fields.push({ key: "username", label: "User name" });
        fields.push({ key: "password", label: reason === "pkcs11" ? "PIN" : "Password", secret: true });
        const choices = [];
        if (enterprise && !prompt) {
            fields.push({ key: "anon", label: "Anonymous identity (optional)" }, { key: "domain", label: "Domain (optional)" });
            choices.push({ key: "eap", label: "Sign-in method", options: [["peap", "PEAP"], ["ttls", "TTLS"], ["pwd", "PWD"]] });
            if (eap === "peap" || eap === "ttls")
                choices.push({ key: "phase2", label: "Inner method",
                               options: (eap === "ttls" ? ["pap", "mschapv2", "mschap", "chap", "gtc", "md5"] : ["mschapv2", "gtc", "md5"])
                                        .map(x => [x, x === "mschapv2" ? "MSCHAPv2" : x.toUpperCase()]) });
        }
        return {
            icon: hidden ? "wifi_find" : "wifi_password",
            title: hidden ? "Join a hidden network" : "Join " + ssid,
            subtitle: hidden ? "Its name and password" : enterprise ? "A work or school network: sign in" : "This network needs a password",
            fields: fields, choices: choices,
            required: (hidden ? ["ssid"] : []).concat(enterprise ? ["username"] : []).concat(["password"]),
            action: "Connect", error: wrong
        };
    }

    function start(values) {
        win.open();
        view.reset(values);
    }
    function clearState() {
        prompt = false; token = ""; reason = ""; setting = ""; vpn = false; fieldsInfo = []; hints = []; eap = "peap";
    }

    function show(name) {
        clearState();
        ssid = name || "";
        hidden = false;
        const net = (NetworkService.wifiNetworks || []).find(n => n.ssid === ssid);
        enterprise = !!(net && net.enterprise);
        start({ eap: "peap", phase2: "mschapv2" });
    }
    function showHidden() {
        clearState();
        ssid = "";
        hidden = true;
        enterprise = false;
        start({});
    }
    function showFromPrompt(tok, name, set, fields, hintList, why, connType, connName, vpnService, fInfo) {
        clearState();
        prompt = true;
        token = tok;
        reason = why || "";
        setting = set || "802-11-wireless-security";
        hints = hintList || [];
        fieldsInfo = fInfo || [];
        const type = connType || "802-11-wireless";
        vpn = type === "vpn" || type === "wireguard";
        ssid = vpn ? (connName || name || "") : (name || connName || "");
        hidden = false;
        enterprise = setting === "802-1x";
        start({ save: !vpn });
    }
    function hide() {
        win.close();
        view.reset({});
    }
    function cancel() {
        if (prompt && token)
            NetworkService.cancelCredentials(token);
        hide();
    }
    function submit(v) {
        if (prompt) {
            let secrets = {};
            if (fieldsInfo.length > 0) {
                for (const f of fieldsInfo)
                    if (v[f.name])
                        secrets[f.name] = v[f.name];
            } else if (certificate) {
                secrets = {};
            } else if (vpn) {
                if (v.password)
                    secrets.password = v.password;
            } else if (setting === "802-1x") {
                if (v.username)
                    secrets.identity = v.username;
                if (v.password)
                    secrets.password = v.password;
            } else {
                secrets.psk = v.password || "";
            }
            NetworkService.submitCredentials(token, secrets, !certificate && !!v.save);
        } else {
            const eapNow = enterprise ? (v.eap || "peap") : "";
            NetworkService.connectToWifi(hidden ? v.ssid : ssid, v.password || "", enterprise ? (v.username || "") : "",
                                         enterprise && eapNow !== "pwd" ? (v.anon || "") : "", enterprise && eapNow !== "pwd" ? (v.domain || "") : "",
                                         hidden, eapNow, enterprise && (eapNow === "peap" || eapNow === "ttls") ? (v.phase2 || (eapNow === "ttls" ? "pap" : "mschapv2")) : "");
        }
        hide();
    }

    // A wrong password: NetworkService asks for this window again.
    Connections {
        target: NetworkService
        function onPasswordDialogShouldReopenChanged() {
            if (!NetworkService.passwordDialogShouldReopen || NetworkService.connectingSSID === "")
                return;
            const name = NetworkService.connectingSSID;
            NetworkService.passwordDialogShouldReopen = false;
            root.show(name);
        }
    }

    DialogWindow {
        id: win
        layer: "archelon:wifi-password"
        onDismissed: root.cancel()
        FormView {
            id: view
            ui: win.ui
            focus: true
            form: root.form
            onSubmit: v => root.submit(v)
            onCancel: root.cancel()
            onChose: (key, value) => {
                if (key === "eap") {
                    root.eap = value;
                    view.set("phase2", value === "ttls" ? "pap" : "mschapv2");
                }
            }
        }
    }
}
