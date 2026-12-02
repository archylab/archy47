// A QR code to scan: the picture on white, a line about it, and (to make one) a text box.
import QtQuick
import "../../ArchelonSettings/Custom/parts"

Sheet {
    id: view
    property string image: ""          // a file path or URL
    property bool editable: false      // the QR generator: type what goes in it
    property bool busy: false
    property alias text: box.text
    property string note: ""
    signal edited(string text)

    function focusInput() {
        if (editable)
            box.takeFocus();
        else
            view.forceActiveFocus();
    }

    buttons: image ? [{ label: "Copy picture", key: "copy" }, { label: "Close", key: "close", primary: true }]
                   : [{ label: "Close", key: "close", primary: true }]

    Field {
        id: box
        visible: view.editable
        ui: view.ui
        width: parent.width
        height: 36
        placeholder: "Text or a link"
        onEdited: t => view.edited(t)
        Keys.onEscapePressed: event => { view.pressed("close"); event.accepted = true; }
    }

    Rectangle {
        width: 248
        height: 248
        anchors.horizontalCenter: parent.horizontalCenter
        radius: view.ui.radius
        color: "white"
        Image {
            id: img
            anchors.fill: parent
            anchors.margins: 12
            source: view.image ? (view.image.startsWith("/") ? "file://" + view.image : view.image) : ""
            fillMode: Image.PreserveAspectFit
            smooth: false
            cache: false
        }
        Text {
            anchors.centerIn: parent
            visible: !view.image
            text: view.busy ? "hourglass_empty" : "qr_code_2"
            font.family: view.ui.iconFont
            font.pixelSize: 64
            color: "#bbbbbb"
        }
    }

    Label {
        visible: view.note !== ""
        ui: view.ui
        text: view.note
        muted: true
        size: 12
        horizontalAlignment: Text.AlignHCenter
    }
}
