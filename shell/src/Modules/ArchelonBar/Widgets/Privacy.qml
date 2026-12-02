// privacyIndicator: the microphone, camera or screen in use (accent: they are recording).
// Each shows only while in use unless its option keeps it there.
import QtQuick
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth

    readonly property var icons: {
        const out = [];
        const on = name => ({ name: name, color: root.ui.accent });
        if (PrivacyService.microphoneActive || root.opt("privacyShowMicIcon"))
            out.push(PrivacyService.microphoneActive ? on("mic") : "mic");
        if (PrivacyService.cameraActive || root.opt("privacyShowCameraIcon"))
            out.push(PrivacyService.cameraActive ? on("videocam") : "videocam");
        if (PrivacyService.screensharingActive || root.opt("privacyShowScreenShareIcon"))
            out.push(PrivacyService.screensharingActive ? on("screen_share") : "screen_share");
        return out;
    }
    shown: icons.length > 0

    BarCell {
        id: cell
        ui: root.ui
        icons: root.icons
        quiet: !PrivacyService.anyPrivacyActive
        hoverable: false
    }
}
