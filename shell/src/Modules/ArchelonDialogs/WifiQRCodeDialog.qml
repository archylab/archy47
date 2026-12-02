// A QR code for the Wi-Fi network (scan it with a phone to join). Replaces
// Modals/WifiQRCodeModal; PopoutService.wifiQRCodeModal: show(ssid), hide().
// NetworkService draws the code (qrencode) into a temporary file and deletes it again.
import QtQuick
import Quickshell
import qs.Services
import "views"

Scope {
    id: root
    readonly property bool shouldBeVisible: win.shown
    property string ssid: ""
    property var files: []

    function show(name) {
        ssid = name || "";
        drop();
        NetworkService.qrCodeForWifi(ssid, response => {
            if (response.error) {
                ToastService.showError("Couldn't make a QR code for " + root.ssid, String(response.error));
                return;
            }
            if (!response.result)
                return;
            root.files = response.result;
            win.open();
        });
    }
    function drop() {
        for (const f of files)
            if (f)
                NetworkService.deleteQrCode(f);
        files = [];
    }
    function hide() {
        win.close();
        drop();
    }

    DialogWindow {
        id: win
        layer: "archelon:wifi-qrcode"
        cardWidth: 340
        onDismissed: root.hide()
        QrView {
            id: view
            ui: win.ui
            focus: true
            icon: "qr_code_2"
            title: root.ssid
            subtitle: "Scan to join this network"
            image: root.files[1] || root.files[0] || ""
            onPressed: key => {
                if (key === "copy")
                    Quickshell.execDetached(["sh", "-c", 'wl-copy --type image/png < "$1"', "sh", view.image]);
                else
                    root.hide();
            }
        }
    }
}
