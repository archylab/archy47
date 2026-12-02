// Make a QR code from text or a link. Replaces Modals/QRGeneratorModal;
// PopoutService.qrGeneratorModal: show(text), hide(). NetworkService draws it (qrencode).
import QtQuick
import Quickshell
import qs.Services
import "views"

Scope {
    id: root
    readonly property bool shouldBeVisible: win.shown
    property var files: []
    property string pending: ""
    property string shown: ""
    property bool busy: false

    function show(text) {
        drop(files);
        files = [];
        shown = "";
        win.open();
        view.text = text || "";
        pending = text || "";
        Qt.callLater(view.focusInput);
        if (pending.trim())
            generate();
    }
    function hide() {
        win.close();
        drop(files);
        files = [];
    }
    function drop(list) {
        for (const f of list || [])
            if (f)
                NetworkService.deleteQrCode(f);
    }
    function generate() {
        const t = pending.trim();
        if (!t || t === shown || busy)
            return;
        busy = true;
        NetworkService.qrCodeForText(t, response => {
            root.busy = false;
            if (response.error) {
                ToastService.showError("Couldn't make the QR code", String(response.error));
                return;
            }
            if (!response.result)
                return;
            if (!win.shown || t !== root.pending.trim()) {
                root.drop(response.result);   // typed on meanwhile, or closed
                if (win.shown)
                    delay.restart();
                return;
            }
            const old = root.files;
            root.files = response.result;
            root.shown = t;
            root.drop(old);
        });
    }
    Timer {
        id: delay
        interval: 250
        onTriggered: root.generate()
    }

    DialogWindow {
        id: win
        layer: "archelon:qr-generator"
        cardWidth: 380
        onDismissed: root.hide()
        QrView {
            id: view
            ui: win.ui
            focus: true
            editable: true
            busy: root.busy
            icon: "qr_code_2"
            title: "QR code"
            subtitle: "Type text or a link to turn it into a code"
            image: root.pending.trim() ? (root.files[1] || root.files[0] || "") : ""
            onEdited: t => {
                root.pending = t;
                delay.restart();
            }
            onPressed: key => {
                if (key === "copy")
                    Quickshell.execDetached(["sh", "-c", 'wl-copy --type image/png < "$1"', "sh", view.image]);
                else
                    root.hide();
            }
        }
    }
}
