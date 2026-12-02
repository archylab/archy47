// Archelon's lock screen: how it looks. Plain QtQuick (every value comes in as a
// property, every click goes out as a signal) so it renders anywhere, including the
// offscreen preview in tests/lock-preview. It holds no password and can't unlock:
// ArchelonLockSurface.qml takes the keys, talks to PAM and fills this in.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes

Item {
    id: view

    // ---- look ------------------------------------------------------------------------
    property color accent: "#0ea5e9"
    property color text: "#f4ecec"
    property color muted: "#b9a9ab"
    property color danger: "#ff6b81"
    property color glass: Qt.rgba(0.06, 0.05, 0.06, 0.55)
    property string font: "Inter"
    property string mono: "JetBrains Mono"
    property string clockFont: mono
    property string iconFont: "Material Symbols Rounded"
    property real radius: 6
    property bool reduceMotion: false

    property url wallpaper: ""
    property int wallpaperFill: Image.PreserveAspectCrop
    property color backdrop: "#101012"
    property real dim: 0.5
    property real blur: 0.35

    // ---- clock -----------------------------------------------------------------------
    property bool showClock: true
    property string timeText: "09:41"
    property string ampmText: ""
    property bool showDate: true
    property string dateText: ""

    // ---- you -------------------------------------------------------------------------
    property string userName: ""
    property url avatar: ""
    property bool showAvatar: true
    property color ringColor: accent
    property real ringWidth: 1
    // How the shell draws a round picture (DCircularImage); without one, a Shape here.
    property Component avatarDelegate: null

    // ---- password --------------------------------------------------------------------
    property bool showField: true
    property int typedLength: 0
    property string placeholder: "Password"
    property bool busy: false          // PAM is checking
    property bool unlocking: false
    property bool failed: false
    property string message: ""
    property bool messageIsHint: false
    property bool capsLock: false
    property bool fingerprint: false   // the reader is listening
    property bool securityKey: false   // a security key can unlock instead
    property string securityKeyHint: ""
    property bool fieldFocused: true

    // ---- around the edges --------------------------------------------------------------
    property string layoutText: ""
    property string weatherText: ""
    property string weatherIcon: ""
    property bool statusBackground: false
    property int batteryLevel: -1
    property bool batteryCharging: false
    property bool batteryLow: false
    property int notifCount: -1        // -1: not shown
    property int notifMode: 1          // 1 count, 2 app names, 3 full content
    property var notifGroups: []       // [{app, count, summary, body}]

    property string mediaTitle: ""
    property string mediaArtist: ""
    property bool mediaPlaying: false
    property bool mediaCanPrev: true
    property bool mediaCanNext: true

    property var powerActions: []      // [{id, icon, label}]
    property string armedAction: ""

    // Lock screen widgets the Settings app added (filled in by the surface).
    property Component extras: null

    signal surfaceClicked
    signal layoutClicked
    signal mediaPrevious
    signal mediaToggle
    signal mediaNext
    signal powerClicked(string id)
    signal securityKeyClicked

    function shake() {
        shakeAnim.restart();
    }

    readonly property real unit: Math.max(0.75, Math.min(1.4, Math.min(width / 1440, height / 900)))
    readonly property int calm: reduceMotion ? 0 : 220

    function tint(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    // ---- the picture behind -------------------------------------------------------------
    Rectangle {
        anchors.fill: parent
        color: view.backdrop
    }

    Image {
        id: wall
        anchors.fill: parent
        source: view.wallpaper
        fillMode: view.wallpaperFill
        sourceSize: Qt.size(Math.max(1, view.width), Math.max(1, view.height))
        asynchronous: false
        cache: true
        smooth: true
        visible: status === Image.Ready && view.blur <= 0
    }

    MultiEffect {
        anchors.fill: parent
        source: wall
        visible: wall.status === Image.Ready && view.blur > 0
        autoPaddingEnabled: false
        blurEnabled: true
        blur: view.blur
        blurMax: 48
    }

    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: view.dim
    }

    // Darker towards the bottom, where the small print is.
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: parent.height * 0.45
        gradient: Gradient {
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.45) }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: view.surfaceClicked()
    }

    // ---- clock and date ---------------------------------------------------------------
    Column {
        id: clockBlock
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.14)
        spacing: Math.round(4 * view.unit)
        visible: view.showClock || view.showDate

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: view.showClock
            spacing: Math.round(10 * view.unit)

            Text {
                id: timeLabel
                text: view.timeText
                color: view.text
                font.family: view.clockFont
                font.pixelSize: Math.round(132 * view.unit)
                font.weight: Font.Light
                font.letterSpacing: -2 * view.unit
            }

            Text {
                anchors.baseline: timeLabel.baseline
                visible: view.ampmText !== ""
                text: view.ampmText
                color: view.muted
                font.family: view.clockFont
                font.pixelSize: Math.round(28 * view.unit)
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: view.showDate && view.dateText !== ""
            text: view.dateText
            color: view.muted
            font.family: view.font
            font.pixelSize: Math.round(20 * view.unit)
            font.letterSpacing: 0.5
        }
    }

    // ---- you, and the password ------------------------------------------------------------
    Column {
        id: authBlock
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(clockBlock.y + clockBlock.height + 48 * view.unit, Math.round(parent.height * 0.5))
        width: Math.min(Math.round(380 * view.unit), parent.width - 48)
        spacing: Math.round(14 * view.unit)

        // Your picture, with a thin ring.
        Item {
            id: avatarBox
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(88 * view.unit)
            height: width
            visible: view.showAvatar

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: view.tint(view.accent, 0.22)

                Text {
                    anchors.centerIn: parent
                    visible: view.avatarDelegate !== null ? view.avatar.toString() === "" : avatarImage.status !== Image.Ready
                    text: view.userName ? view.userName.charAt(0).toUpperCase() : "person"
                    font.family: view.userName ? view.font : view.iconFont
                    font.pixelSize: parent.width * 0.42
                    font.weight: Font.Medium
                    color: view.text
                }
            }

            Loader {
                anchors.fill: parent
                active: view.avatarDelegate !== null && view.avatar.toString() !== ""
                sourceComponent: view.avatarDelegate
            }

            Image {
                id: avatarImage
                anchors.fill: parent
                source: view.avatarDelegate === null ? view.avatar : ""
                sourceSize: Qt.size(width * 2, height * 2)
                fillMode: Image.PreserveAspectCrop
                asynchronous: false
                visible: false
            }

            // The picture, cut to a circle (a Shape filled with the image: no shader needed).
            Shape {
                anchors.fill: parent
                visible: avatarImage.status === Image.Ready && view.avatarDelegate === null
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeWidth: -1
                    strokeColor: "transparent"
                    fillItem: avatarImage
                    startX: 0
                    startY: avatarBox.height / 2

                    PathArc {
                        x: avatarBox.width
                        y: avatarBox.height / 2
                        radiusX: avatarBox.width / 2
                        radiusY: avatarBox.height / 2
                    }
                    PathArc {
                        x: 0
                        y: avatarBox.height / 2
                        radiusX: avatarBox.width / 2
                        radiusY: avatarBox.height / 2
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: -Math.max(2, view.ringWidth * 3)
                radius: width / 2
                color: "transparent"
                border.width: view.ringWidth
                border.color: view.ringColor
                visible: view.ringWidth > 0
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: view.userName !== ""
            text: view.userName
            color: view.text
            font.family: view.font
            font.pixelSize: Math.round(20 * view.unit)
            font.weight: Font.Medium
        }

        // The password field: a thin accent outline, dots for what's typed.
        Item {
            id: fieldHolder
            width: parent.width
            height: Math.round(48 * view.unit)
            opacity: view.showField ? 1 : 0
            visible: opacity > 0

            Behavior on opacity {
                NumberAnimation { duration: view.calm; easing.type: Easing.OutCubic }
            }

            Rectangle {
                id: field
                width: parent.width
                height: parent.height
                radius: view.radius
                color: view.glass
                border.width: view.failed ? 1.5 : 1
                border.color: view.failed ? view.danger : (view.fieldFocused ? view.accent : view.tint(view.text, 0.35))

                Behavior on border.color {
                    ColorAnimation { duration: view.calm }
                }

                transform: Translate { id: shakeShift }

                // Left: lock, fingerprint or security key.
                Text {
                    id: leadIcon
                    anchors.left: parent.left
                    anchors.leftMargin: Math.round(14 * view.unit)
                    anchors.verticalCenter: parent.verticalCenter
                    text: view.unlocking ? "lock_open" : (view.fingerprint ? "fingerprint" : "lock")
                    font.family: view.iconFont
                    font.pixelSize: Math.round(20 * view.unit)
                    color: view.failed ? view.danger : (view.fingerprint ? view.accent : view.muted)
                }

                Item {
                    id: textArea
                    anchors.left: leadIcon.right
                    anchors.leftMargin: Math.round(12 * view.unit)
                    anchors.right: trail.left
                    anchors.rightMargin: Math.round(8 * view.unit)
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    clip: true

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: view.typedLength === 0
                        width: parent.width
                        elide: Text.ElideRight
                        text: view.placeholder
                        color: view.busy || view.unlocking ? view.accent : view.muted
                        font.family: view.font
                        font.pixelSize: Math.round(16 * view.unit)
                    }

                    Row {
                        id: dots
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.min(0, textArea.width - width - caret.width - 4)
                        spacing: Math.round(7 * view.unit)
                        visible: view.typedLength > 0

                        Repeater {
                            model: Math.min(view.typedLength, 64)

                            Rectangle {
                                width: Math.round(8 * view.unit)
                                height: width
                                radius: width / 2
                                color: view.failed ? view.danger : view.text
                                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                            }
                        }
                    }

                    Rectangle {
                        id: caret
                        anchors.verticalCenter: parent.verticalCenter
                        x: view.typedLength > 0 ? dots.x + dots.width + 6 : 0
                        width: 1.5
                        height: Math.round(20 * view.unit)
                        color: view.accent
                        visible: view.fieldFocused && !view.busy && !view.unlocking && view.typedLength > 0
                        opacity: blink.on ? 1 : 0

                        Timer {
                            id: blink
                            property bool on: true
                            interval: 530
                            repeat: true
                            running: caret.visible && !view.reduceMotion
                            onTriggered: on = !on
                            onRunningChanged: on = true
                        }
                    }
                }

                // Right: a security key button, or a quiet "checking" pulse.
                Row {
                    id: trail
                    anchors.right: parent.right
                    anchors.rightMargin: Math.round(10 * view.unit)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Math.round(6 * view.unit)

                    Rectangle {
                        width: Math.round(8 * view.unit)
                        height: width
                        radius: width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: view.accent
                        visible: view.busy || view.unlocking

                        SequentialAnimation on opacity {
                            running: (view.busy || view.unlocking) && !view.reduceMotion
                            loops: Animation.Infinite
                            NumberAnimation { from: 1; to: 0.25; duration: 600; easing.type: Easing.InOutSine }
                            NumberAnimation { from: 0.25; to: 1; duration: 600; easing.type: Easing.InOutSine }
                        }
                    }

                    Text {
                        id: keyButton
                        visible: view.securityKey && !view.busy && !view.unlocking
                        anchors.verticalCenter: parent.verticalCenter
                        text: "passkey"
                        font.family: view.iconFont
                        font.pixelSize: Math.round(20 * view.unit)
                        color: keyArea.containsMouse ? view.accent : view.muted

                        MouseArea {
                            id: keyArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.securityKeyClicked()
                        }
                    }

                    Text {
                        visible: !view.busy && !view.unlocking && view.typedLength > 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "arrow_forward"
                        font.family: view.iconFont
                        font.pixelSize: Math.round(20 * view.unit)
                        color: view.accent
                    }
                }
            }
        }

        // What happened: wrong password, the reader, the security key, caps lock.
        Column {
            width: parent.width
            spacing: Math.round(6 * view.unit)

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                maximumLineCount: 3
                elide: Text.ElideRight
                text: view.message
                visible: text !== ""
                color: view.messageIsHint ? view.muted : view.danger
                font.family: view.font
                font.pixelSize: Math.round(14 * view.unit)
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6
                visible: view.capsLock

                Text {
                    text: "keyboard_capslock"
                    font.family: view.iconFont
                    font.pixelSize: Math.round(16 * view.unit)
                    color: view.danger
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: "Caps Lock is on"
                    color: view.danger
                    font.family: view.font
                    font.pixelSize: Math.round(14 * view.unit)
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }

    SequentialAnimation {
        id: shakeAnim
        NumberAnimation { target: shakeShift; property: "x"; to: 10; duration: view.reduceMotion ? 0 : 60; easing.type: Easing.OutQuad }
        NumberAnimation { target: shakeShift; property: "x"; to: -8; duration: view.reduceMotion ? 0 : 90; easing.type: Easing.InOutQuad }
        NumberAnimation { target: shakeShift; property: "x"; to: 5; duration: view.reduceMotion ? 0 : 80; easing.type: Easing.InOutQuad }
        NumberAnimation { target: shakeShift; property: "x"; to: 0; duration: view.reduceMotion ? 0 : 70; easing.type: Easing.OutQuad }
    }

    // ---- top right: keyboard layout, weather, battery, notifications -------------------------
    component Chip: Item {
        id: chip
        property string icon: ""
        property string label: ""
        property color tone: view.text
        signal clicked
        property bool clickable: false
        implicitWidth: chipRow.implicitWidth
        implicitHeight: chipRow.implicitHeight
        Row {
            id: chipRow
            spacing: Math.round(6 * view.unit)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.icon
                visible: text !== ""
                font.family: view.iconFont
                font.pixelSize: Math.round(18 * view.unit)
                color: chip.tone
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.label
                visible: text !== ""
                font.family: view.mono
                font.pixelSize: Math.round(14 * view.unit)
                color: chip.tone
            }
        }
        MouseArea {
            anchors.fill: parent
            anchors.margins: -6
            enabled: chip.clickable
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }

    Rectangle {
        anchors.fill: statusRow
        anchors.margins: -Math.round(10 * view.unit)
        anchors.leftMargin: -Math.round(16 * view.unit)
        anchors.rightMargin: -Math.round(16 * view.unit)
        radius: view.radius
        color: view.glass
        border.width: 1
        border.color: view.tint(view.text, 0.12)
        visible: view.statusBackground && statusRow.width > 0
    }

    Row {
        id: statusRow
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: Math.round(view.statusBackground ? 38 * view.unit : 28 * view.unit)
        spacing: Math.round(22 * view.unit)

        Chip {
            visible: view.layoutText !== ""
            icon: "keyboard"
            label: view.layoutText.toUpperCase()
            clickable: true
            onClicked: view.layoutClicked()
        }
        Chip {
            visible: view.weatherText !== ""
            icon: view.weatherIcon
            label: view.weatherText
        }
        Chip {
            visible: view.notifCount > 0
            icon: "notifications"
            label: String(view.notifCount)
        }
        Chip {
            visible: view.batteryLevel >= 0
            icon: view.batteryCharging ? "battery_charging_full" : (view.batteryLevel >= 90 ? "battery_full" : (view.batteryLevel >= 60 ? "battery_5_bar" : (view.batteryLevel >= 35 ? "battery_3_bar" : (view.batteryLevel >= 15 ? "battery_2_bar" : "battery_alert"))))
            label: view.batteryLevel + "%"
            tone: view.batteryLow && !view.batteryCharging ? view.danger : view.text
        }
    }

    // ---- top left: who wrote (app names, or the messages themselves) ---------------------------
    Column {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: Math.round(28 * view.unit)
        width: Math.min(Math.round(340 * view.unit), parent.width * 0.3)
        spacing: Math.round(8 * view.unit)
        visible: view.notifMode > 1 && view.notifGroups.length > 0

        Repeater {
            model: view.notifGroups.slice(0, view.notifMode === 3 ? 4 : 6)

            Rectangle {
                id: card
                required property var modelData
                width: parent.width
                height: cardCol.implicitHeight + Math.round(18 * view.unit)
                radius: view.radius
                color: view.glass
                border.width: 1
                border.color: view.tint(view.text, 0.12)

                Column {
                    id: cardCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Math.round(12 * view.unit)
                    anchors.rightMargin: Math.round(12 * view.unit)
                    spacing: 2

                    Row {
                        width: parent.width
                        spacing: 8
                        Text {
                            width: parent.width - countText.width - 8
                            text: card.modelData.app || ""
                            elide: Text.ElideRight
                            color: view.text
                            font.family: view.font
                            font.pixelSize: Math.round(14 * view.unit)
                            font.weight: Font.Medium
                        }
                        Text {
                            id: countText
                            text: (card.modelData.count || 0) > 1 ? String(card.modelData.count) : ""
                            color: view.muted
                            font.family: view.mono
                            font.pixelSize: Math.round(13 * view.unit)
                        }
                    }
                    Text {
                        width: parent.width
                        visible: view.notifMode === 3 && text !== ""
                        text: card.modelData.summary || ""
                        elide: Text.ElideRight
                        color: view.text
                        font.family: view.font
                        font.pixelSize: Math.round(13 * view.unit)
                    }
                    Text {
                        width: parent.width
                        visible: view.notifMode === 3 && text !== ""
                        text: card.modelData.body || ""
                        elide: Text.ElideRight
                        maximumLineCount: 2
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                        color: view.muted
                        font.family: view.font
                        font.pixelSize: Math.round(13 * view.unit)
                    }
                }
            }
        }
    }

    // ---- bottom: now playing, power ------------------------------------------------------
    Rectangle {
        id: media
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.round(32 * view.unit)
        visible: view.mediaTitle !== ""
        width: Math.min(mediaRow.implicitWidth + Math.round(28 * view.unit), parent.width * 0.5)
        height: Math.round(46 * view.unit)
        radius: view.radius
        color: view.glass
        border.width: 1
        border.color: view.tint(view.text, 0.12)

        Row {
            id: mediaRow
            anchors.centerIn: parent
            spacing: Math.round(10 * view.unit)

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "music_note"
                font.family: view.iconFont
                font.pixelSize: Math.round(18 * view.unit)
                color: view.accent
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, view.width * 0.5 - Math.round(160 * view.unit))
                elide: Text.ElideRight
                text: view.mediaArtist ? view.mediaTitle + "  ·  " + view.mediaArtist : view.mediaTitle
                color: view.text
                font.family: view.font
                font.pixelSize: Math.round(14 * view.unit)
            }
            Repeater {
                model: [
                    { icon: "skip_previous", act: "prev", on: view.mediaCanPrev },
                    { icon: view.mediaPlaying ? "pause" : "play_arrow", act: "toggle", on: true },
                    { icon: "skip_next", act: "next", on: view.mediaCanNext }
                ]
                Text {
                    required property var modelData
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.icon
                    font.family: view.iconFont
                    font.pixelSize: Math.round(22 * view.unit)
                    color: !modelData.on ? view.tint(view.muted, 0.4) : (ma.containsMouse ? view.accent : view.text)
                    MouseArea {
                        id: ma
                        anchors.fill: parent
                        anchors.margins: -4
                        enabled: parent.modelData.on
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: parent.modelData.act === "prev" ? view.mediaPrevious() : (parent.modelData.act === "next" ? view.mediaNext() : view.mediaToggle())
                    }
                }
            }
        }
    }

    Row {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Math.round(28 * view.unit)
        spacing: Math.round(10 * view.unit)

        Repeater {
            model: view.powerActions

            Rectangle {
                id: pb
                required property var modelData
                readonly property bool armed: view.armedAction === modelData.id
                height: Math.round(40 * view.unit)
                width: armed ? armedRow.implicitWidth + Math.round(24 * view.unit) : height
                radius: view.radius
                color: armed ? view.tint(view.danger, 0.22) : (pbArea.containsMouse ? view.tint(view.text, 0.12) : view.glass)
                border.width: 1
                border.color: armed ? view.danger : view.tint(view.text, 0.14)

                Behavior on width {
                    NumberAnimation { duration: view.calm; easing.type: Easing.OutCubic }
                }

                Row {
                    id: armedRow
                    anchors.centerIn: parent
                    spacing: 8
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: pb.modelData.icon
                        font.family: view.iconFont
                        font.pixelSize: Math.round(20 * view.unit)
                        color: pb.armed ? view.danger : view.text
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: pb.armed
                        text: "Click again to " + pb.modelData.label.toLowerCase()
                        color: view.text
                        font.family: view.font
                        font.pixelSize: Math.round(13 * view.unit)
                    }
                }

                MouseArea {
                    id: pbArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.powerClicked(pb.modelData.id)
                }

                Rectangle {
                    // the name, above, on hover
                    visible: pbArea.containsMouse && !pb.armed
                    anchors.bottom: parent.top
                    anchors.bottomMargin: 8
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: tipText.implicitWidth + 16
                    height: tipText.implicitHeight + 8
                    radius: view.radius
                    color: view.glass
                    Text {
                        id: tipText
                        anchors.centerIn: parent
                        text: pb.modelData.label
                        color: view.text
                        font.family: view.font
                        font.pixelSize: Math.round(12 * view.unit)
                    }
                }
            }
        }
    }

    // ---- bottom left: other lock screen widgets ------------------------------------------
    Loader {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: Math.round(28 * view.unit)
        sourceComponent: view.extras
        active: view.extras !== null
    }
}
