// VPN (replaces Modules/DBar/Popouts/VpnPopout): your VPNs, click one to connect or
// disconnect; the list is Settings' own (ArchelonSettings/Custom/VpnList.qml), so options
// and importing work here too. DMSShell creates it in `vpnPopoutLoader`;
// PopoutService.openVpn / toggleVpn / closeVpn and the bar's VPN widget open it.
import QtQuick
import qs.Common
import qs.DCommon.Common
import qs.Services
import qs.Widgets
import "../ArchelonSettings/Custom"

DPopout {
    id: root

    layerNamespace: "archelon:vpn"
    property var triggerScreen: null

    popupWidth: 380
    popupHeight: contentLoader.item ? contentLoader.item.implicitHeight : 320
    triggerWidth: 70
    positioning: ""
    screen: triggerScreen
    shouldBeVisible: false
    contentHandlesKeys: true

    onBackgroundClicked: close()
    onShouldBeVisibleChanged: {
        if (!shouldBeVisible)
            return;
        NetworkService.getState();
        Qt.callLater(() => contentLoader.item?.forceActiveFocus());
    }

    readonly property var ui: ({
        surface: Theme.surfaceContainer,
        alpha: SettingsData.popupTransparency,
        text: Theme.surfaceText,
        muted: Theme.surfaceVariantText,
        accent: Theme.primary,
        onAccent: Theme.primaryText,
        danger: Theme.error,
        font: Theme.fontFamily,
        mono: Theme.monoFontFamily,
        iconFont: Fonts.icons,
        radius: Theme.cornerRadius
    })

    readonly property string note: {
        const names = NetworkService.activeNames || [];
        if (NetworkService.vpnIsBusy)
            return "Connecting…";
        if (!NetworkService.vpnConnected || !names.length)
            return "Not connected";
        return names.length > 1 ? names[0] + " +" + (names.length - 1) : names[0];
    }

    content: Component {
        ListPanel {
            ui: root.ui
            icon: NetworkService.vpnConnected ? "vpn_lock" : "vpn_key"
            title: "VPN"
            note: root.note
            maxHeight: root.maxBodyHeight > 0 ? root.maxBodyHeight : 640
            onSettingsRequested: {
                root.close();
                Qt.callLater(() => PopoutService.openSettingsWithTab("network"));
            }
            onCloseRequested: root.close()

            VpnList {
                ui: root.ui
                width: 378
            }
        }
    }
}
