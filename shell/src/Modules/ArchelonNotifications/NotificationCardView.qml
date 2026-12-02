// One notification as a card: app, time, summary, body, image, actions, inline reply.
// Plain QtQuick: values and colours come in as properties, what the user does goes out as
// signals, so it renders anywhere (tests/notifications-preview included). Used by the
// popups and the centre.
pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: card

    // Look: {surface, text, quiet, accent, line (accent outline), hair (neutral), font, icons, radius, ms}
    property var ui: ({})
    property real summarySize: 13
    property real bodySize: 13

    property string app: ""
    property string appIcon: ""     // an image URL, or "" for the bell glyph
    property string image: ""       // a picture sent with it (avatar, screenshot)
    property string summary: ""
    property string body: ""        // rich text, already reduced to what we allow
    property string time: ""
    property int urgency: 1         // 0 low, 1 normal, 2 urgent
    property var actions: []        // [{id, text}]
    property bool canReply: false
    property string replyHint: "Reply"
    property bool compact: false
    property bool privacy: false    // hide the body and picture
    property bool framed: true      // its own surface and outline (false inside the centre)
    property real progress: -1      // time left, 1..0; -1 hides the line
    property int count: 1           // cards in this stack
    property bool layered: false    // show the stack as cards behind
    property bool expanded: false   // the whole body, not three lines
    property bool stackOpen: false  // the rest of the stack is shown below
    property bool closable: true
    property bool showApp: true     // false in the centre, where the group names the app

    readonly property bool hovered: hover.hovered
    readonly property bool replying: replyField.visible
    readonly property bool urgent: urgency === 2

    signal closed()
    signal action(string id)
    signal clicked()
    signal replied(string text)
    signal stackClicked()

    implicitHeight: box.height + (layered && count > 1 && !stackOpen ? Math.min(count - 1, 2) * 4 : 0)

    function c(name, fallback) { return ui && ui[name] !== undefined ? ui[name] : fallback; }

    // Cards waiting behind this one, peeking out underneath.
    Repeater {
        model: card.layered && card.count > 1 && !card.stackOpen && card.framed ? Math.min(card.count - 1, 2) : 0
        Rectangle {
            required property int index
            x: (index + 1) * 6
            width: card.width - x * 2
            y: box.height - 8 + (index + 1) * 4
            height: 8
            z: -1 - index
            radius: card.c("radius", 2)
            color: card.c("surface", "#141012")
            border.width: 1
            border.color: card.c("line", "#800ea5e9")
            opacity: 0.9 - index * 0.3
        }
    }

    Rectangle {
        id: box
        width: parent.width
        height: col.implicitHeight + pad * 2
        readonly property real pad: card.compact ? 10 : 12
        radius: card.c("radius", 2)
        color: card.framed ? card.c("surface", "#141012") : "transparent"
        border.width: card.framed ? 1 : 0
        border.color: card.urgent ? card.c("accent", "#0ea5e9") : card.c("line", "#800ea5e9")
        clip: true

        HoverHandler { id: hover }
        // A click on the card; right click puts it away, as anywhere else.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => mouse.button === Qt.RightButton ? card.closed() : card.clicked()
        }

        Column {
            id: col
            x: box.pad
            y: box.pad
            width: box.width - box.pad * 2
            spacing: card.compact ? 4 : 6

            // App, time, how many more, close.
            Item {
                width: parent.width
                height: 18

                Item {
                    id: appIconBox
                    visible: card.showApp
                    width: visible ? 16 : 0; height: 16
                    anchors.verticalCenter: parent.verticalCenter
                    Image {
                        id: appImg
                        anchors.fill: parent
                        source: card.appIcon
                        sourceSize: Qt.size(32, 32)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        visible: status === Image.Ready
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: !appImg.visible
                        text: "notifications"
                        font.family: card.c("icons", "Material Symbols Rounded")
                        font.pixelSize: 15
                        color: card.c("quiet", "#9c8b8d")
                    }
                }
                Text {
                    id: appName
                    visible: card.showApp
                    anchors.left: appIconBox.right
                    anchors.leftMargin: visible ? 6 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: visible ? Math.min(implicitWidth, parent.width - 16 - timeText.implicitWidth - tail.width - 30) : 0
                    text: card.app
                    elide: Text.ElideRight
                    font.family: card.c("font", "Inter")
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: card.c("quiet", "#9c8b8d")
                }
                Text {
                    id: timeText
                    anchors.left: appName.right
                    anchors.leftMargin: card.showApp ? 6 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: card.urgent ? (card.time ? card.time + " · urgent" : "urgent") : card.time
                    font.family: card.c("font", "Inter")
                    font.pixelSize: 12
                    color: card.urgent ? card.c("accent", "#0ea5e9") : card.c("quiet", "#9c8b8d")
                    opacity: card.urgent ? 1 : 0.8
                }
                Row {
                    id: tail
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    // "+2": more from this app; click to open the stack.
                    Rectangle {
                        visible: card.count > 1
                        width: more.implicitWidth + 10; height: 18
                        radius: card.c("radius", 2)
                        color: "transparent"
                        border.width: 1
                        border.color: card.c("hair", "#26ffffff")
                        Text {
                            id: more
                            anchors.centerIn: parent
                            text: card.stackOpen ? "less" : "+" + (card.count - 1)
                            font.family: card.c("font", "Inter")
                            font.pixelSize: 11
                            color: card.c("text", "#f0dede")
                        }
                        MouseArea { anchors.fill: parent; onClicked: card.stackClicked() }
                    }
                    Text {
                        visible: card.closable
                        width: 18; height: 18
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: "close"
                        font.family: card.c("icons", "Material Symbols Rounded")
                        font.pixelSize: 16
                        color: closeHover.hovered ? card.c("text", "#f0dede") : card.c("quiet", "#9c8b8d")
                        opacity: card.hovered || !card.framed ? 1 : 0.6
                        HoverHandler { id: closeHover }
                        MouseArea { anchors.fill: parent; onClicked: card.closed() }
                    }
                }
            }

            // Summary and body, with the picture beside them.
            Item {
                width: parent.width
                height: Math.max(texts.implicitHeight, pic.visible ? pic.height : 0)
                visible: card.summary !== "" || bodyText.visible

                Column {
                    id: texts
                    width: parent.width - (pic.visible ? pic.width + 10 : 0)
                    spacing: 2
                    Text {
                        width: parent.width
                        visible: text !== ""
                        text: card.summary
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        maximumLineCount: card.compact ? 1 : 2
                        elide: Text.ElideRight
                        font.family: card.c("font", "Inter")
                        font.pixelSize: card.summarySize
                        font.weight: Font.DemiBold
                        color: card.c("text", "#f0dede")
                    }
                    Text {
                        id: bodyText
                        width: parent.width
                        visible: !card.privacy && card.body !== ""
                        text: card.body
                        textFormat: Text.StyledText
                        wrapMode: Text.Wrap
                        maximumLineCount: card.expanded ? 30 : (card.compact ? 1 : 3)
                        elide: Text.ElideRight
                        font.family: card.c("font", "Inter")
                        font.pixelSize: card.bodySize
                        color: card.c("quiet", "#9c8b8d")
                        linkColor: card.c("text", "#f0dede")
                        onLinkActivated: link => Qt.openUrlExternally(link)
                        HoverHandler { cursorShape: bodyText.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    }
                }
                Image {
                    id: pic
                    anchors.right: parent.right
                    width: card.compact ? 32 : 44; height: width
                    source: card.privacy ? "" : card.image
                    sourceSize: Qt.size(96, 96)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: card.image !== "" && !card.privacy && status === Image.Ready
                }
            }

            // Actions, and the reply field once Reply is pressed.
            Flow {
                width: parent.width
                spacing: 6
                visible: (card.actions.length > 0 || card.canReply) && !replyField.visible
                Repeater {
                    model: card.actions.concat(card.canReply ? [{ id: "\u0000reply", text: card.replyHint || "Reply" }] : [])
                    delegate: chip
                }
            }

            Rectangle {
                id: replyField
                visible: false
                width: parent.width
                height: 30
                radius: card.c("radius", 2)
                color: "transparent"
                border.width: 1
                border.color: card.c("accent", "#0ea5e9")
                TextInput {
                    id: replyInput
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 30
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    font.family: card.c("font", "Inter")
                    font.pixelSize: card.bodySize
                    color: card.c("text", "#f0dede")
                    selectionColor: card.c("accent", "#0ea5e9")
                    onAccepted: if (text.trim() !== "") card.replied(text)
                    Keys.onEscapePressed: { text = ""; replyField.visible = false; }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: replyInput.text === ""
                        text: card.replyHint || "Reply"
                        font: replyInput.font
                        color: card.c("quiet", "#9c8b8d")
                    }
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: "send"
                    font.family: card.c("icons", "Material Symbols Rounded")
                    font.pixelSize: 16
                    color: card.c("accent", "#0ea5e9")
                    MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: if (replyInput.text.trim() !== "") card.replied(replyInput.text) }
                }
            }
        }

        // Time left before it goes, a hairline along the bottom.
        Rectangle {
            visible: card.progress >= 0
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 3
            x: box.pad
            height: 1
            width: Math.max(0, (parent.width - box.pad * 2) * card.progress)
            color: card.c("quiet", "#9c8b8d")
            opacity: 0.5
        }
    }

    Component {
        id: chip
        Rectangle {
            id: ch
            required property var modelData
            width: Math.min(label.implicitWidth + 20, col.width)
            height: 26
            radius: card.c("radius", 2)
            color: chipHover.hovered ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
            border.width: 1
            border.color: chipHover.hovered ? card.c("accent", "#0ea5e9") : card.c("hair", "#26ffffff")
            Text {
                id: label
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 20)
                elide: Text.ElideRight
                text: ch.modelData.text
                font.family: card.c("font", "Inter")
                font.pixelSize: 12
                color: card.c("text", "#f0dede")
            }
            HoverHandler { id: chipHover }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    if (ch.modelData.id === "\u0000reply") {
                        replyField.visible = true;
                        replyInput.forceActiveFocus();
                    } else {
                        card.action(ch.modelData.id);
                    }
                }
            }
        }
    }

    // For the preview: open the reply field without a click.
    function startReply() {
        replyField.visible = true;
        replyInput.forceActiveFocus();
    }
}
