// A small form in a Sheet: text boxes, choices and switches, then Cancel and the action.
// `form` (from the controller):
//   { icon, title, subtitle,
//     warning: { text, detail?, error? },             a boxed note (an untrusted certificate)
//     fields:  [{ key, label, secret?, mono?, placeholder? }],
//     choices: [{ key, label, options: [[value, "Label"]] }],
//     toggles: [{ key, label }],
//     required: [keys that must not be empty], action: "Connect", danger?: bool,
//     error: "Wrong password" }                         shown under the boxes
// `values` holds what's typed and chosen (start values come in with `reset(values)`).
// submit(values) on Enter or the action; cancel() on Esc or Cancel; chose(key, value)
// when a choice or switch changes (the controller may change the form for it).
import QtQuick
import "../../ArchelonSettings/Custom/parts"

Sheet {
    id: view
    property var form: ({})
    property var values: ({})
    signal submit(var values)
    signal cancel()
    signal chose(string key, var value)

    function reset(v) {
        values = Object.assign({}, v || {});
        Qt.callLater(focusFirst);
    }
    function focusFirst() {
        const f = fieldRepeater.itemAt(0);
        if (f)
            f.box.takeFocus();
        else
            view.forceActiveFocus();
    }
    function set(key, value) {
        const v = Object.assign({}, values);
        v[key] = value;
        values = v;
    }
    readonly property bool ready: (form.required || []).every(k => String(values[k] || "").length > 0)

    icon: form.icon || ""
    title: form.title || ""
    subtitle: form.subtitle || ""
    buttons: [{ label: form.cancel || "Cancel", key: "cancel" },
              { label: form.action || "OK", key: "ok", primary: !form.danger, danger: !!form.danger, enabled: view.ready }]
    onPressed: key => {
        if (key === "ok") {
            if (view.ready)
                view.submit(view.values);
        } else {
            view.cancel();
        }
    }

    Rectangle {
        id: warnBox
        visible: !!view.form.warning
        width: parent.width
        height: warnCol.implicitHeight + 20
        radius: view.ui.radius
        readonly property color tone: view.form.warning && view.form.warning.error ? view.ui.danger : view.ui.accent
        color: Qt.rgba(tone.r, tone.g, tone.b, 0.10)
        border.width: 1
        border.color: Qt.rgba(tone.r, tone.g, tone.b, 0.5)
        Column {
            id: warnCol
            x: 10; y: 10
            width: parent.width - 20
            spacing: 6
            Label { ui: view.ui; text: view.form.warning ? view.form.warning.text : ""; size: 12 }
            Label {
                ui: view.ui
                visible: text !== ""
                text: view.form.warning ? (view.form.warning.detail || "") : ""
                mono: true
                size: 12
                wrapMode: Text.WrapAnywhere
                color: warnBox.tone
            }
        }
    }

    Repeater {
        id: fieldRepeater
        model: view.form.fields || []
        Column {
            id: fieldItem
            required property var modelData
            required property int index
            property alias box: box
            width: parent.width
            spacing: 5
            Label { ui: view.ui; text: fieldItem.modelData.label; size: 12; muted: true }
            Field {
                id: box
                ui: view.ui
                width: parent.width
                height: 36
                password: !!fieldItem.modelData.secret && !reveal.on
                mono: !!fieldItem.modelData.mono
                placeholder: fieldItem.modelData.placeholder || ""
                text: view.values[fieldItem.modelData.key] || ""
                onEdited: t => view.set(fieldItem.modelData.key, t)
                onAccepted: {
                    const next = fieldRepeater.itemAt(fieldItem.index + 1);
                    if (next)
                        next.box.takeFocus();
                    else if (view.ready)
                        view.submit(view.values);
                }
                Keys.onEscapePressed: event => { view.cancel(); event.accepted = true; }
                // Show what's typed (a password).
                Text {
                    id: reveal
                    property bool on: false
                    visible: !!fieldItem.modelData.secret
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: on ? "visibility_off" : "visibility"
                    font.family: view.ui.iconFont
                    font.pixelSize: 18
                    color: view.ui.muted
                    MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: reveal.on = !reveal.on }
                }
            }
        }
    }

    Label {
        visible: !!view.form.error
        text: view.form.error || ""
        ui: view.ui
        size: 12
        color: view.ui.danger
    }

    Repeater {
        model: view.form.choices || []
        Column {
            required property var modelData
            width: parent.width
            spacing: 5
            Label { ui: view.ui; text: parent.modelData.label; size: 12; muted: true }
            Segments {
                ui: view.ui
                options: parent.modelData.options
                value: view.values[parent.modelData.key]
                onChosen: v => { view.set(parent.modelData.key, v); view.chose(parent.modelData.key, v); }
            }
        }
    }

    Repeater {
        model: view.form.toggles || []
        Item {
            required property var modelData
            width: parent.width
            height: 26
            Label { ui: view.ui; text: parent.modelData.label; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 50 }
            Toggle {
                ui: view.ui
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                checked: !!view.values[parent.modelData.key]
                onToggled: on => { view.set(parent.modelData.key, on); view.chose(parent.modelData.key, on); }
            }
        }
    }
}
