// The battery popout: the charge, what it's doing and for how long, the last hours as a
// small chart, health and the rest, the power mode. Plain QtQuick (ArchelonBattery.qml
// fills it; tests/popouts-preview draws it with made-up values).
import QtQuick
import "popouts.js" as P

FocusScope {
    id: view

    property var ui: ({})
    // { level (0-100), icon, state ("Charging", "On battery"…), time ("2h 10m left"), low, charging }
    property var battery: ({})
    property var stats: []          // [{ label, value }]
    property var profiles: []       // [{ id, name, icon }]
    property int profile: -1        // the current one's id
    property var history: []        // [[unix time, percent, upower state]], oldest first
    property real rangeStart: 0
    property real rangeEnd: 0
    property var devices: []        // other batteries (mouse, headphones): [{ name, icon, level }]
    readonly property int pad: 14

    signal profilePicked(int id)
    signal settingsRequested()
    signal closeRequested()

    width: 360
    implicitHeight: col.implicitHeight + pad * 2 + 2
    focus: true
    Keys.onEscapePressed: view.closeRequested()

    Panel { ui: view.ui }

    Column {
        id: col
        x: view.pad
        y: view.pad
        width: view.width - view.pad * 2
        spacing: 12

        // The charge.
        Item {
            width: parent.width
            height: 44
            Text {
                id: big
                anchors.verticalCenter: parent.verticalCenter
                text: view.battery.icon || "battery_full"
                font.family: view.ui.iconFont
                font.pixelSize: 32
                color: view.battery.low ? view.ui.danger : view.battery.charging ? view.ui.accent : view.ui.text
            }
            Text {
                id: pct
                anchors.left: big.right
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                visible: view.battery.present !== false
                width: visible ? implicitWidth : 0
                text: Math.round(view.battery.level || 0) + " %"
                font.family: view.ui.mono
                font.pixelSize: 26
                color: view.battery.low ? view.ui.danger : view.ui.text
            }
            Column {
                anchors.left: pct.right
                anchors.leftMargin: pct.visible ? 14 : 0
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                Text {
                    width: parent.width
                    text: view.battery.state || ""
                    font.family: view.ui.font
                    font.pixelSize: 13
                    color: view.ui.text
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    visible: !!view.battery.time
                    text: view.battery.time || ""
                    font.family: view.ui.font
                    font.pixelSize: 12
                    color: view.ui.muted
                    elide: Text.ElideRight
                }
            }
        }

        // The level as a bar.
        Rectangle {
            visible: view.battery.present !== false
            width: parent.width
            height: 6
            radius: view.ui.radius
            color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.08)
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, (view.battery.level || 0) / 100))
                height: parent.height
                radius: view.ui.radius
                color: view.battery.low ? view.ui.danger : view.ui.accent
            }
        }

        // The last hours.
        Item {
            id: chartBox
            visible: view.history.length > 1 && view.rangeEnd > view.rangeStart
            width: parent.width
            height: 86
            Text {
                id: chartLabel
                text: {
                    const h = Math.max(1, Math.round((view.rangeEnd - view.rangeStart) / 3600));
                    return h === 1 ? "The last hour" : "The last " + h + " hours";
                }
                font.family: view.ui.font
                font.pixelSize: 11
                color: view.ui.muted
            }
            Canvas {
                id: chart
                anchors.top: chartLabel.bottom
                anchors.topMargin: 4
                width: parent.width
                height: parent.height - chartLabel.height - 4
                property var samples: view.history
                property color line: view.ui.accent
                property color plug: view.ui.text
                onSamplesChanged: requestPaint()
                onWidthChanged: requestPaint()
                onPaint: {
                    const g = getContext("2d");
                    g.reset();
                    const w = width, h = height, d = samples || [];
                    const t0 = view.rangeStart, t1 = view.rangeEnd;
                    if (d.length < 2 || t1 <= t0)
                        return;
                    const X = t => (t - t0) / (t1 - t0) * w;
                    const Y = v => h - 1 - v / 100 * (h - 2);
                    // guides at 50 % and the bottom
                    g.strokeStyle = Qt.rgba(plug.r, plug.g, plug.b, 0.08);
                    g.lineWidth = 1;
                    g.beginPath(); g.moveTo(0, Math.round(Y(50)) + 0.5); g.lineTo(w, Math.round(Y(50)) + 0.5); g.stroke();
                    g.beginPath(); g.moveTo(0, h - 0.5); g.lineTo(w, h - 0.5); g.stroke();
                    // on the charger: a faint band under the line
                    g.fillStyle = Qt.rgba(line.r, line.g, line.b, 0.10);
                    for (let i = 0; i < d.length - 1; i++) {
                        if (P.pluggedState(d[i][2]))
                            g.fillRect(X(d[i][0]), 0, Math.max(1, X(d[i + 1][0]) - X(d[i][0])), h);
                    }
                    // the charge
                    g.strokeStyle = line;
                    g.lineWidth = 1.5;
                    g.beginPath();
                    let started = false;
                    for (const s of d) {
                        if (s[2] === 0) { started = false; continue; }
                        if (!started) { g.moveTo(X(s[0]), Y(s[1])); started = true; }
                        else g.lineTo(X(s[0]), Y(s[1]));
                    }
                    g.stroke();
                }
            }
        }

        // Health and the rest.
        Column {
            visible: view.stats.length > 0
            width: parent.width
            spacing: 2
            Repeater {
                model: view.stats
                Item {
                    required property var modelData
                    width: parent.width
                    height: 22
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.label
                        font.family: view.ui.font
                        font.pixelSize: 13
                        color: view.ui.muted
                    }
                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.value
                        font.family: view.ui.mono
                        font.pixelSize: 13
                        color: modelData.warn ? view.ui.danger : view.ui.text
                    }
                }
            }
        }

        // Other batteries.
        Column {
            visible: view.devices.length > 0
            width: parent.width
            spacing: 2
            Repeater {
                model: view.devices
                Item {
                    required property var modelData
                    width: parent.width
                    height: 24
                    Text {
                        id: devIcon
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.icon || "battery_full"
                        font.family: view.ui.iconFont
                        font.pixelSize: 16
                        color: view.ui.muted
                    }
                    Text {
                        anchors.left: devIcon.right
                        anchors.leftMargin: 8
                        anchors.right: devLevel.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.name
                        font.family: view.ui.font
                        font.pixelSize: 13
                        color: view.ui.text
                        elide: Text.ElideRight
                    }
                    Text {
                        id: devLevel
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(modelData.level) + " %"
                        font.family: view.ui.mono
                        font.pixelSize: 13
                        color: view.ui.text
                    }
                }
            }
        }

        // Power mode.
        Column {
            visible: view.profiles.length > 0
            width: parent.width
            spacing: 6
            Text {
                text: "Power mode"
                font.family: view.ui.font
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: view.ui.muted
            }
            Row {
                id: seg
                width: parent.width
                spacing: 4
                Repeater {
                    model: view.profiles
                    Rectangle {
                        id: choice
                        required property var modelData
                        readonly property bool on: modelData.id === view.profile
                        width: (seg.width - seg.spacing * (view.profiles.length - 1)) / view.profiles.length
                        height: 34
                        radius: view.ui.radius
                        color: on ? Qt.rgba(view.ui.accent.r, view.ui.accent.g, view.ui.accent.b, 0.18)
                             : choiceMouse.containsMouse ? Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.10)
                             : Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.05)
                        border.width: on ? 1 : 0
                        border.color: Qt.rgba(view.ui.accent.r, view.ui.accent.g, view.ui.accent.b, 0.6)
                        Row {
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: choice.modelData.icon
                                font.family: view.ui.iconFont
                                font.pixelSize: 16
                                color: choice.on ? view.ui.accent : view.ui.muted
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: choice.modelData.name
                                font.family: view.ui.font
                                font.pixelSize: 12
                                color: choice.on ? view.ui.accent : view.ui.text
                            }
                        }
                        MouseArea {
                            id: choiceMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.profilePicked(choice.modelData.id)
                        }
                    }
                }
            }
        }

        TextButton {
            ui: view.ui
            icon: "settings"
            text: "Power & battery settings"
            onClicked: view.settingsRequested()
        }
    }
}
