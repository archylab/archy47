// A Bluetooth device asks something while pairing: a PIN or passkey to type, a code to
// compare, or whether it may connect. Opens by itself when the shell's Bluetooth agent
// (bluetoothctl, run by BluetoothService) asks (BluetoothService.pairingRequest). Replaces Modals/BluetoothPairingModal;
// PopoutService.bluetoothPairingModal: show(pairingData), token, shouldBeVisible.
import QtQuick
import Quickshell
import qs.Services
import "views"

Scope {
    id: root
    readonly property bool shouldBeVisible: win.shown
    property string token: ""
    property string deviceName: ""
    property string requestType: ""
    property int passkey: 0

    readonly property string code: String(passkey).padStart(6, "0")
    readonly property var form: {
        const name = deviceName || "The device";
        switch (requestType) {
        case "pin":
            return { icon: "bluetooth", title: "Pair with " + name, subtitle: "Type the PIN the device shows, or 0000 if it has none",
                     fields: [{ key: "pin", label: "PIN", mono: true }], required: ["pin"], action: "Pair" };
        case "passkey":
            return { icon: "bluetooth", title: "Pair with " + name, subtitle: "Type the six numbers the device shows",
                     fields: [{ key: "passkey", label: "Passkey", mono: true }], required: ["passkey"], action: "Pair" };
        case "confirm":
            return { icon: "bluetooth", title: "Pair with " + name, subtitle: "Does the device show this code?",
                     warning: { text: "Code", detail: code }, required: [], action: "It matches" };
        case "display-passkey":
            return { icon: "bluetooth", title: "Pair with " + name, subtitle: "Type this code on the device",
                     warning: { text: "Code", detail: code }, required: [], action: "Done" };
        }
        return { icon: "bluetooth", title: name + " wants to connect", subtitle: "Allow it?", required: [], action: "Allow" };
    }

    function show(data) {
        if (!data)
            return;
        if (win.shown && token && token !== data.token)
            BluetoothService.cancelPairing(token);
        token = data.token || "";
        deviceName = data.deviceName || data.deviceAddr || "";
        requestType = data.requestType || "";
        passkey = data.passkey || 0;
        win.open();
        view.reset({});
    }
    function cancel() {
        if (token)
            BluetoothService.cancelPairing(token);
        token = "";
        win.close();
    }
    function submit(v) {
        const secrets = {};
        if (requestType === "pin")
            secrets.pin = v.pin || "";
        else if (requestType === "passkey")
            secrets.passkey = v.passkey || "";
        else
            secrets.decision = "yes";
        BluetoothService.submitPairing(token, secrets);
        token = "";
        win.close();
    }

    Connections {
        target: BluetoothService
        function onPairingRequest(data) {
            if (data && data.token && data.token === root.token && win.shown)
                return;
            root.show(data);
        }
        function onPairingCanceled(token) {
            if (token === root.token) {
                root.token = "";
                win.close();
            }
        }
    }

    DialogWindow {
        id: win
        layer: "archelon:bluetooth-pairing"
        cardWidth: 420
        onDismissed: root.cancel()
        FormView {
            id: view
            ui: win.ui
            focus: true
            form: root.form
            onSubmit: v => root.submit(v)
            onCancel: root.cancel()
        }
    }
}
