import QtQuick
import Quickshell.Io
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import "../Common/PamStack.js" as PamStack

// Archelon: a minimal password prompt. No title bar or close button: a lock badge,
// one line saying what wants access, a pill password field, and two quiet buttons.
// Enter confirms, Escape cancels. Logic is upstream's, only the layout changed.
DDialog {
    id: root

    property var currentFlow: PolkitService.agent?.flow
    property string passwordInput: ""
    property bool isLoading: false
    property bool awaitingFprintForPassword: false
    readonly property string inputPromptLabel: (root.currentFlow?.inputPrompt ?? "").replace(/[\s:]+$/, "")

    property string polkitEtcPamText: ""
    property string polkitLibPamText: ""
    property string systemAuthPamText: ""
    property string commonAuthPamText: ""
    property string passwordAuthPamText: ""
    readonly property bool polkitPamHasFprint: {
        const polkitText = polkitEtcPamText !== "" ? polkitEtcPamText : polkitLibPamText;
        if (!polkitText)
            return false;
        return PamStack.moduleEnabled(polkitText, "pam_fprintd") || (polkitText.includes("system-auth") && PamStack.moduleEnabled(systemAuthPamText, "pam_fprintd")) || (polkitText.includes("common-auth") && PamStack.moduleEnabled(commonAuthPamText, "pam_fprintd")) || (polkitText.includes("password-auth") && PamStack.moduleEnabled(passwordAuthPamText, "pam_fprintd"));
    }

    signal cancelRequested
    signal closeRequested
    signal authenticationSucceeded

    focus: true

    title: I18n.tr("Authentication Required")
    popout: true
    maximumWidth: 380
    acceptEnabled: !root.isLoading
    onRejected: cancelAuth()
    onAccepted: submitAuth()

    function focusPasswordField() {
        passwordField.forceActiveFocus();
    }

    function reset() {
        passwordInput = "";
        isLoading = false;
        awaitingFprintForPassword = false;
    }

    function _commitSubmit() {
        isLoading = true;
        awaitingFprintForPassword = false;
        currentFlow.submit(passwordInput);
        passwordInput = "";
    }

    function submitAuth() {
        if (!currentFlow || isLoading)
            return;
        if (!currentFlow.isResponseRequired) {
            awaitingFprintForPassword = true;
            return;
        }
        _commitSubmit();
    }

    function cancelAuth() {
        awaitingFprintForPassword = false;
        cancelRequested();
    }

    Connections {
        target: root.currentFlow
        enabled: root.currentFlow !== null

        function onIsResponseRequiredChanged() {
            if (!root.currentFlow.isResponseRequired)
                return;
            if (root.awaitingFprintForPassword && root.passwordInput !== "") {
                root._commitSubmit();
                return;
            }
            root.awaitingFprintForPassword = false;
            root.isLoading = false;
            passwordField.forceActiveFocus();
        }

        function onAuthenticationSucceeded() {
            root.authenticationSucceeded();
            root.closeRequested();
        }

        function onAuthenticationFailed() {
            root.isLoading = false;
            passwordField.shake();
        }

        function onAuthenticationRequestCancelled() {
            root.closeRequested();
        }
    }

    FileView {
        path: "/etc/pam.d/polkit-1"
        printErrors: false
        onLoaded: root.polkitEtcPamText = text()
        onLoadFailed: root.polkitEtcPamText = ""
    }

    FileView {
        path: "/usr/lib/pam.d/polkit-1"
        printErrors: false
        onLoaded: root.polkitLibPamText = text()
        onLoadFailed: root.polkitLibPamText = ""
    }

    FileView {
        path: "/etc/pam.d/system-auth"
        printErrors: false
        onLoaded: root.systemAuthPamText = text()
        onLoadFailed: root.systemAuthPamText = ""
    }

    FileView {
        path: "/etc/pam.d/common-auth"
        printErrors: false
        onLoaded: root.commonAuthPamText = text()
        onLoadFailed: root.commonAuthPamText = ""
    }

    FileView {
        path: "/etc/pam.d/password-auth"
        printErrors: false
        onLoaded: root.passwordAuthPamText = text()
        onLoadFailed: root.passwordAuthPamText = ""
    }

    Item {
        width: parent.width
        height: Theme.spacingS
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: 52
        height: 52
        radius: width / 2
        color: PolkitService.authFailed ? Theme.withAlpha(Theme.error, 0.16) : Theme.withAlpha(Theme.primary, 0.14)

        DIcon {
            anchors.centerIn: parent
            name: root.polkitPamHasFprint ? "fingerprint" : "lock"
            size: 26
            filled: true
            color: PolkitService.authFailed ? Theme.error : Theme.primary
        }

        Behavior on color {
            ColorAnimation { duration: 180 }
        }
    }

    StyledText {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: I18n.tr("Authenticate")
        font.pixelSize: Theme.fontSizeXLarge
        font.weight: Theme.fontWeightMedium
        color: Theme.surfaceText
    }

    StyledText {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        // polkit says "Authentication is needed to run `/usr/bin/foo' as the super user"
        text: {
            const m = (root.currentFlow?.message ?? "").replace(/`([^']*)'/g, "$1");
            const run = m.match(/^Authentication is needed to run (.+) as the super user\.?$/);
            return run ? I18n.tr("Run %1 as administrator").arg(run[1]) : m;
        }
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.Wrap
        maximumLineCount: 3
        elide: Text.ElideRight
        visible: text !== ""
    }

    Item {
        width: parent.width
        height: Theme.spacingXS
    }

    DTextField {
        id: passwordField

        width: parent.width
        expressive: true
        controlHeight: 48
        cornerRadius: controlHeight / 2
        placeholderText: root.inputPromptLabel || I18n.tr("Password")
        isError: PolkitService.authFailed
        font.pixelSize: Theme.fontSizeMedium
        textColor: Theme.surfaceText
        text: root.passwordInput
        echoMode: (root.currentFlow?.responseVisible ?? false) ? TextInput.Normal : TextInput.Password
        busy: root.isLoading
        enabled: !root.isLoading
        onTextEdited: root.passwordInput = text
        onAccepted: root.submitAuth()
    }

    StyledText {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: (root.currentFlow?.supplementaryMessage ?? "") || (PolkitService.authFailed ? I18n.tr("Wrong password, try again") : "")
        font.pixelSize: Theme.fontSizeSmall
        color: (PolkitService.authFailed || (root.currentFlow?.supplementaryIsError ?? false)) ? Theme.error : Theme.surfaceVariantText
        wrapMode: Text.Wrap
        visible: text !== ""
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Theme.spacingS

        DButton {
            text: I18n.tr("Cancel")
            variant: "text"
            onClicked: root.cancelAuth()
        }

        DButton {
            text: I18n.tr("Unlock")
            variant: "tonal"
            enabled: !root.isLoading && root.passwordInput !== ""
            busy: root.isLoading
            onClicked: root.submitAuth()
        }
    }
}
