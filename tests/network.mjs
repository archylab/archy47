// The nmcli parsing behind NetworkService (shell/src/Services/NetworkManager.js), run in
// Node on captured nmcli output: the same file the shell loads, minus `.pragma library`.
// Run: node tests/network.mjs (from the repo root)
import { readFileSync } from "node:fs";

const src = readFileSync("shell/src/Services/NetworkManager.js", "utf8").replace(/^\.pragma library\n/, "");
const N = new Function(src + "\nreturn { splitTerse, parseState, failureKind, errorText, addedUuid, addedName, parseVpnData, parseDeviceInfo, parseVpnPlugins, importTypeFor, wifiQrPayload, keyMgmtFor };")();

let fails = 0, count = 0;
function expect(label, got, want) {
  count++;
  const ok = JSON.stringify(got) === JSON.stringify(want);
  if (ok) console.log("  ok    " + label);
  else { fails++; console.log(`  FAIL  ${label}\n        got:  ${JSON.stringify(got)}\n        want: ${JSON.stringify(want)}`); }
}

console.log("== terse lines");
expect("escaped colons", N.splitTerse("*:6A\\:07\\:1D:My\\:Net:Infra"), ["*", "6A:07:1D", "My:Net", "Infra"]);
expect("escaped backslash", N.splitTerse("a\\\\b:c"), ["a\\b", "c"]);
expect("empty fields", N.splitTerse("p2p:wifi-p2p:disconnected::"), ["p2p", "wifi-p2p", "disconnected", "", ""]);

const out = `@@radio
enabled:enabled:missing:enabled
@@dev
wlan0:wifi:connected:Home:11111111-1111-1111-1111-111111111111
enp1s0:ethernet:unavailable::
wg0:wireguard:connected (externally):wg-work:33333333-3333-3333-3333-333333333333
lo:loopback:connected (externally):lo:44444444-4444-4444-4444-444444444444
@@show
GENERAL.DEVICE:wlan0
GENERAL.TYPE:wifi
GENERAL.HWADDR:F4:7B:09:8B:39:22
GENERAL.DRIVER:iwlwifi
IP4.ADDRESS[1]:192.168.0.60/24
CAPABILITIES.SPEED:2161 Mb/s
WIFI-PROPERTIES.AP:yes

GENERAL.DEVICE:enp1s0
GENERAL.TYPE:ethernet
GENERAL.HWADDR:08:8F:C3:3E:8F:F2
GENERAL.DRIVER:r8169
CAPABILITIES.SPEED:unknown
@@con
Home:11111111-1111-1111-1111-111111111111:802-11-wireless:wlan0:yes:yes:activated
Cafe\\: guest:22222222-2222-2222-2222-222222222222:802-11-wireless::no:no:
wg-work:33333333-3333-3333-3333-333333333333:wireguard:wg0:yes:no:activated
Office VPN:55555555-5555-5555-5555-555555555555:vpn::no:no:
Hotspot:66666666-6666-6666-6666-666666666666:802-11-wireless::no:no:
Wired connection 1:77777777-7777-7777-7777-777777777777:802-3-ethernet::no:yes:
@@wifi
*:6A\\:07\\:1D\\:BC\\:7F\\:D4:Home:Infra:40:5200 MHz:270 Mbit/s:79:WPA2:wlan0
 :6A\\:07\\:1D\\:BC\\:7F\\:D5:Home:Infra:6:2437 MHz:130 Mbit/s:90:WPA2:wlan0
 :AA\\:BB\\:CC\\:DD\\:EE\\:FF:Uni:Infra:11:2462 MHz:130 Mbit/s:50:WPA2 802.1X:wlan0
 :AA\\:BB\\:CC\\:DD\\:EE\\:00::Infra:11:2462 MHz:130 Mbit/s:40:WPA2:wlan0
 :AA\\:BB\\:CC\\:DD\\:EE\\:01:Free:Infra:1:2412 MHz:54 Mbit/s:30::wlan0
@@prof
connection.uuid:11111111-1111-1111-1111-111111111111
connection.interface-name:
802-11-wireless.ssid:Home
802-11-wireless.mode:infrastructure
802-11-wireless.band:
802-11-wireless-security.key-mgmt:wpa-psk
connection.uuid:22222222-2222-2222-2222-222222222222
connection.interface-name:
802-11-wireless.ssid:Cafe: guest
802-11-wireless.mode:infrastructure
802-11-wireless.band:
connection.uuid:33333333-3333-3333-3333-333333333333
connection.interface-name:wg0
connection.uuid:55555555-5555-5555-5555-555555555555
connection.interface-name:
vpn.service-type:org.freedesktop.NetworkManager.openvpn
connection.uuid:66666666-6666-6666-6666-666666666666
connection.interface-name:wlan0
802-11-wireless.ssid:Archelon
802-11-wireless.mode:ap
802-11-wireless.band:a
802-11-wireless-security.key-mgmt:wpa-psk
`;
const st = N.parseState(out);
console.log("== state");
expect("radios", [st.wifiEnabled, st.cellularEnabled, st.wifiHardwareEnabled], [true, true, true]);
expect("wifi device", st.wifiDevices.map(d => [d.name, d.state, d.connected, d.ip, d.apCapable]), [["wlan0", "activated", true, "192.168.0.60", true]]);
expect("ethernet device", st.ethernetDevices.map(d => [d.name, d.state, d.speed, d.driver]), [["enp1s0", "unavailable", 0, "r8169"]]);
expect("current network", [st.wifiConnected, st.wifiSSID, st.wifiSignal, st.networkStatus], [true, "Home", 79, "wifi"]);
expect("one entry per name, strongest AP, hidden left out", st.wifiNetworks.map(n => [n.ssid, n.signal, n.connected, n.saved, n.secured, n.enterprise]),
       [["Home", 90, true, true, true, false], ["Uni", 50, false, false, true, true], ["Free", 30, false, false, false, false]]);
expect("saved networks (not the hotspot), out of range", st.savedWifiNetworks.map(n => [n.ssid, n.outOfRange, n.autoconnect, n.connected]),
       [["Home", false, true, true], ["Cafe: guest", true, false, false]]);
expect("access points kept for info", st.accessPoints.filter(a => a.ssid === "Home").map(a => a.frequency), [5200, 2437]);
expect("vpn profiles", st.vpnProfiles.map(p => [p.name, p.type, p.serviceType]), [["wg-work", "wireguard", ""], ["Office VPN", "vpn", "org.freedesktop.NetworkManager.openvpn"]]);
expect("vpn active", st.vpnActive.map(v => [v.name, v.state]), [["wg-work", "activated"]]);
expect("wired profiles", st.wiredConnections.map(c => [c.id, c.isActive]), [["Wired connection 1", false]]);
expect("hotspot", [st.hotspotSupported, st.hotspotConfigured, st.hotspotEnabled, st.hotspotSSID, st.hotspotBand, st.hotspotSecured], [true, true, false, "Archelon", "5", true]);
expect("NetworkManager stopped: empty", N.parseState("").wifiNetworks, []);

console.log("== errors and output");
expect("secrets", N.failureKind("Error: Connection activation failed: Secrets were required, but not provided."), "secrets");
expect("not found", N.failureKind("Error: No network with SSID 'x' found."), "not-found");
expect("error text", N.errorText("Error: Connection activation failed: The Wi-Fi network could not be found\nHint: use 'journalctl -xe NM_CONNECTION=x' to get more details."), "The Wi-Fi network could not be found");
expect("added uuid", N.addedUuid("Connection 'my vpn' (0d6a4b0e-4b5c-4b1e-9a3b-6a8c2f1e2d3c) successfully added."), "0d6a4b0e-4b5c-4b1e-9a3b-6a8c2f1e2d3c");
expect("added name", N.addedName("Connection 'my vpn' (0d6a4b0e-4b5c-4b1e-9a3b-6a8c2f1e2d3c) successfully added."), "my vpn");
expect("vpn.data", N.parseVpnData("connection-type = password, remote = vpn.example.com:1194, username = kim"), { "connection-type": "password", remote: "vpn.example.com:1194", username: "kim" });
const info = N.parseDeviceInfo("GENERAL.DEVICE:enp1s0\nGENERAL.DRIVER:r8169\nGENERAL.HWADDR:08:8F:C3:3E:8F:F2\nCAPABILITIES.SPEED:1000 Mb/s\nIP4.ADDRESS[1]:10.0.0.2/24\nIP4.GATEWAY:10.0.0.1\nIP4.DNS[1]:10.0.0.1\nIP4.DNS[2]:1.1.1.1\nIP6.GATEWAY:\n");
expect("device info", [info.iface, info.speed, info.hwAddr, info.IPv4s.ips, info.IPv4s.dns, info.IPv6s.ips], ["enp1s0", 1000, "08:8F:C3:3E:8F:F2", ["10.0.0.2/24"], "10.0.0.1, 1.1.1.1", []]);

console.log("== VPN files and plugins");
const plugins = N.parseVpnPlugins("@@file /usr/lib/NetworkManager/VPN/nm-openvpn-service.name\n[VPN Connection]\nname=openvpn\nservice=org.freedesktop.NetworkManager.openvpn\n");
expect("plugins", plugins.map(p => [p.importType, p.fileExtensions]), [["wireguard", [".conf"]], ["openvpn", [".ovpn", ".conf"]]]);
expect("wireguard .conf", N.importTypeFor("/x/wg0.conf", "[Interface]\nPrivateKey = x\n", plugins), "wireguard");
expect("openvpn .ovpn", N.importTypeFor("/x/a.ovpn", "client\nremote a 1194\n", plugins), "openvpn");
expect("openvpn .conf", N.importTypeFor("/x/a.conf", "client\ndev tun\n", plugins), "openvpn");

console.log("== Wi-Fi details");
expect("key mgmt WPA2", N.keyMgmtFor("WPA2"), "wpa-psk");
expect("key mgmt WPA3 only", N.keyMgmtFor("WPA3"), "sae");
expect("key mgmt transition", N.keyMgmtFor("WPA2 WPA3"), "wpa-psk");
expect("key mgmt enterprise", N.keyMgmtFor("WPA2 802.1X"), "wpa-eap");
expect("QR payload", N.wifiQrPayload("My;Net", "pa:ss", "wpa-psk"), "WIFI:T:WPA;S:My\\;Net;P:pa\\:ss;;");
expect("QR open", N.wifiQrPayload("Free", "", ""), "WIFI:T:nopass;S:Free;;");

console.log(fails ? `\n${fails} of ${count} failed` : `\nall ${count} passed`);
process.exit(fails ? 1 : 0);
