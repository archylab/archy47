// What the power menu offers: SettingsData.powerMenuActions that this computer supports,
// then the extras (firmware setup, boot entries, custom buttons), in plain words.
import QtQuick
import qs.Common
import qs.DCommon.Common
import qs.Services
import "popouts.js" as P

QtObject {
    readonly property var list: {
        const ids = (SettingsData.powerMenuActions || ["lock", "suspend", "reboot", "poweroff", "logout"])
            .filter(a => SessionService.isPowerActionSupported(a))
            .concat(SessionService.extraPowerActions || []);
        return ids.map(id => P.powerAction(id, SessionService.getPowerActionData(id)));
    }
    readonly property bool confirm: SettingsData.powerActionConfirm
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
    readonly property string who: UserInfoService.username && UserInfoService.hostname ? UserInfoService.username + "@" + UserInfoService.hostname : ""
}
