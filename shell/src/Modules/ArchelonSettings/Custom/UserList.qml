// Lock › Users: your picture, the people who can log in here (click one for its options:
// administrator, new password, remove), and adding someone. Changes to accounts ask for
// your password (UsersService runs them through pkexec).
// PortalService.profileImage / setProfileImage, UserInfoService, UsersService (users,
// refresh, createUser, setAdmin, setGreeterAccess, setPassword, deleteUser, canDelete,
// isValidUsername, userExists, operationCompleted), GreeterService.available.
import QtQuick
import Quickshell
import qs.Common
import qs.Services
import qs.Modals.FileBrowser
import "parts"

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    property string openUser: ""
    property bool adding: false
    property string message: ""
    property bool messageBad: false
    property bool working: false
    property string deleteArmed: ""

    Component.onCompleted: { UsersService.refresh(); GreeterService.ensureDetected(); }

    Connections {
        target: UsersService
        function onOperationCompleted(op, username, success, msg) {
            list.working = false;
            list.message = success ? msg || "Done" : msg || "That didn't work";
            list.messageBad = !success;
            if (success && op === "create") { list.adding = false; newName.text = ""; newPass.text = ""; newPass2.text = ""; }
            if (success && op === "delete") list.openUser = "";
            UsersService.refresh();
        }
    }

    // Your picture.
    Item {
        width: list.width
        height: 72
        Rectangle {
            id: avatar
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            width: 44; height: 44; radius: 22
            color: Qt.rgba(list.ui.accent.r, list.ui.accent.g, list.ui.accent.b, 0.18)
            clip: true
            Text {
                visible: pic.status !== Image.Ready
                anchors.centerIn: parent
                text: "person"
                font.family: list.ui.iconFont
                font.pixelSize: 26
                color: list.ui.accent
            }
            Image {
                id: pic
                anchors.fill: parent
                source: PortalService.profileImageUrl || ""
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 88
                sourceSize.height: 88
                asynchronous: true
            }
        }
        Column {
            anchors.left: avatar.right
            anchors.leftMargin: 14
            anchors.right: picButtons.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Text { width: parent.width; text: UserInfoService.fullName || UserInfoService.username; font.family: list.ui.font; font.pixelSize: 15; font.weight: Font.DemiBold; color: list.ui.text; elide: Text.ElideRight }
            Text { width: parent.width; text: UserInfoService.username; font.family: list.ui.font; font.pixelSize: 12; color: list.ui.muted; elide: Text.ElideRight }
        }
        Row {
            id: picButtons
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Pill { ui: list.ui; label: "Change picture"; onClicked: { browser.active = true; if (browser.item) browser.item.open(); } }
            Pill { ui: list.ui; icon: "close"; visible: PortalService.profileImage !== ""; onClicked: PortalService.setProfileImage("") }
        }
    }
    LazyLoader {
        id: browser
        active: false
        FileBrowserModal {
            browserTitle: "Choose a picture"
            bucket: "profile"
            showHiddenFiles: true
            filters: ["*.jpg", "*.jpeg", "*.png", "*.bmp", "*.gif", "*.webp", "*.jxl", "*.avif", "*.heif", "*.svg"]
            onAccepted: paths => PortalService.setProfileImage(paths[0])
            onDialogClosed: Qt.callLater(() => browser.active = false)
        }
    }

    // The people.
    Repeater {
        model: UsersService.users
        Column {
            id: person
            required property var modelData
            readonly property string name: modelData.username
            readonly property bool open: list.openUser === name
            readonly property bool me: name === UserInfoService.username
            readonly property bool lastAdmin: modelData.isAdmin && UsersService.adminMembers.length <= 1
            width: list.width

            Line {
                ui: list.ui
                icon: person.modelData.isAdmin ? "admin_panel_settings" : "person"
                title: person.name + (person.modelData.gecos && person.modelData.gecos !== person.name ? " · " + person.modelData.gecos : "")
                detail: [person.me ? "You" : "", person.modelData.isAdmin ? "Administrator" : "Standard",
                         GreeterService.available && person.modelData.isGreeter ? "Login screen sync" : ""].filter(x => x).join(" · ")
                active: person.open
                onClicked: { list.openUser = person.open ? "" : person.name; list.deleteArmed = ""; }
            }
            Option {
                visible: person.open
                ui: list.ui; indent: 54
                label: "Administrator"
                detail: person.lastAdmin ? "The only administrator stays one" : "Can install software and change the system (" + UsersService.adminGroup + " group)"
                Toggle {
                    ui: list.ui
                    enabled: !person.lastAdmin && !list.working
                    opacity: enabled ? 1 : 0.5
                    checked: person.modelData.isAdmin
                    onToggled: on => { list.working = true; UsersService.setAdmin(person.name, on, null); }
                }
            }
            Option {
                visible: person.open && GreeterService.available
                ui: list.ui; indent: 54
                label: "Login screen sync"
                detail: "Lets them publish their look to the login screen (" + UsersService.greeterGroup + " group)"
                Toggle {
                    ui: list.ui
                    enabled: !list.working
                    checked: person.modelData.isGreeter
                    onToggled: on => { list.working = true; UsersService.setGreeterAccess(person.name, on, null); }
                }
            }
            Option {
                visible: person.open
                ui: list.ui; indent: 54
                label: "New password"
                Row {
                    spacing: 6
                    Field { id: pw; ui: list.ui; width: 180; password: true; placeholder: "Password"
                            onAccepted: setPw.clicked() }
                    Pill { id: setPw; ui: list.ui; label: "Set"; enabled: pw.text.length > 0 && !list.working
                           onClicked: { list.working = true; UsersService.setPassword(person.name, pw.text, null); pw.text = ""; } }
                }
            }
            Option {
                visible: person.open && !person.me
                ui: list.ui; indent: 54
                label: list.deleteArmed === person.name ? "Press again to remove " + person.name : "Remove this user"
                detail: UsersService.canDelete(person.name) ? "Deletes their home folder too" : "The only administrator can't be removed"
                Pill {
                    ui: list.ui; danger: true
                    label: list.deleteArmed === person.name ? "Remove" : "Remove…"
                    enabled: UsersService.canDelete(person.name) && !list.working
                    onClicked: {
                        if (list.deleteArmed !== person.name) { list.deleteArmed = person.name; return; }
                        list.deleteArmed = "";
                        list.working = true;
                        UsersService.deleteUser(person.name, null);
                    }
                }
            }
        }
    }
    // Adding someone.
    Line {
        ui: list.ui
        icon: list.adding ? "expand_less" : "person_add"
        title: "Add a user"
        onClicked: list.adding = !list.adding
    }
    Column {
        id: form
        visible: list.adding
        width: list.width
        readonly property bool nameBad: newName.text.length > 0 && (!UsersService.isValidUsername(newName.text) || UsersService.userExists(newName.text))
        Option {
            ui: list.ui; indent: 54; label: "Username"
            detail: form.nameBad ? (UsersService.userExists(newName.text) ? "That name is taken" : "Lower-case letters, digits, - and _") : ""
            Field { id: newName; ui: list.ui; width: 220; placeholder: "e.g. sam" }
        }
        Option {
            ui: list.ui; indent: 54; label: "Password"
            Field { id: newPass; ui: list.ui; width: 220; password: true }
        }
        Option {
            ui: list.ui; indent: 54; label: "Password again"
            detail: newPass2.text.length > 0 && newPass2.text !== newPass.text ? "The passwords don't match" : ""
            Field { id: newPass2; ui: list.ui; width: 220; password: true }
        }
        Option {
            ui: list.ui; indent: 54; label: "Administrator"
            Toggle { id: newAdmin; ui: list.ui; onToggled: on => checked = on }
        }
        Item {
            width: list.width
            height: 52
            Pill {
                anchors.right: parent.right
                anchors.rightMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                ui: list.ui
                primary: true
                label: list.working ? "Adding…" : "Add user"
                enabled: !list.working && !form.nameBad && newName.text.length > 0 && newPass.text.length > 0 && newPass.text === newPass2.text
                onClicked: { list.working = true; UsersService.createUser(newName.text, newPass.text, newAdmin.checked, false, null); }
            }
        }
    }
    Note {
        visible: list.message !== ""
        ui: list.ui
        text: list.message
        color: list.messageBad ? "#ef4444" : list.ui.muted
    }
}
