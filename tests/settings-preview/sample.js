.pragma library
// A small schema for the preview (tests/settings-preview), shaped like the real one.
var SECTIONS = [
  { id: "network", title: "Wi-Fi & Network", icon: "wifi", blurb: "Wi-Fi, cables and VPNs", rows: [ { custom: "WifiList" } ] },
  { id: "bluetooth", title: "Bluetooth", icon: "bluetooth", rows: [] },
  { id: "sound", title: "Sound", icon: "volume_up", rows: [] },
  { id: "displays", title: "Displays", icon: "monitor", rows: [] },
  { id: "appearance", title: "Appearance", icon: "palette", blurb: "Colours, the look of the shell, the wallpaper and fonts", rows: [
    { group: "Colour" },
    { choice: "cmd:theme", label: "Accent", options: [["crimson","Crimson"],["ember","Ember"],["amber","Amber"],["forest","Forest"],["ocean","Ocean"],["indigo","Indigo"],["violet","Violet"],["rose","Rose"],["mono","Mono"],["grey","Grey"],["white","White"],["wallpaper","From the wallpaper"]] },
    { choice: "cmd:mode", label: "Mode", options: [["dark","Dark"],["light","Light"]] },
    { group: "Look" },
    { choice: "cmd:style", label: "Style", hint: "Fonts, corners, glass, the bar and borders, all at once",
      options: [["agent","Agent"],["elegant","Elegant"],["pixel","Pixel"],["default","Plain"]] },
    { slider: "cornerRadius", label: "Corner radius", min: 0, max: 24, unit: "px" },
    { toggle: "blurEnabled", label: "Frosted glass", hint: "Blur behind the bar and panels" },
    { slider: "panelTransparency", label: "Panel opacity", min: 0.3, max: 1, step: 0.05, unit: "%", when: "blurEnabled" },
    { group: "Text" },
    { slider: "fontScale", label: "Text size", min: 0.8, max: 1.4, step: 0.05 },
    { text: "fontFamily", label: "Font", placeholder: "Google Sans Flex" },
    { page: "advanced", label: "Advanced", hint: "Animations, shadows, cursor" }
  ], pages: { advanced: { title: "Advanced", rows: [
    { group: "Motion" },
    { choice: "animationSpeed", label: "Animations", options: [[0,"Off"],[1,"Fast"],[2,"Normal"],[3,"Gentle"]] },
    { group: "Shadows" },
    { toggle: "m3ElevationEnabled", label: "Shadows" },
    { slider: "m3ElevationOpacity", label: "Shadow strength", min: 0, max: 100, unit: "%", when: "m3ElevationEnabled" },
    { color: "cursorColor", label: "Highlight colour" }
  ] } } },
  { id: "desktop", title: "Desktop", icon: "dashboard", rows: [] },
  { id: "notifications", title: "Notifications", icon: "notifications", blurb: "Pop-ups, do not disturb, and what shows where", rows: [
    { toggle: "session:doNotDisturb", label: "Do not disturb", hint: "Pop-ups wait in the notification centre", keywords: ["dnd"] },
    { group: "Pop-ups" },
    { choice: "notificationPopupPosition", label: "Position", options: [[0,"Top right"],[2,"Top left"],[-1,"Top centre"],[5,"Bottom centre"],[3,"Bottom right"],[1,"Bottom left"]] },
    { slider: "notificationTimeoutNormal", label: "Stay for", min: 1000, max: 30000, step: 500, unit: "ms" },
    { toggle: "notificationFocusedMonitor", label: "Only on the screen you're using" },
    { action: "Send a test notification", icon: "send", call: "testNotification" },
    { group: "History" },
    { toggle: "notificationHistoryEnabled", label: "Keep a history" },
    { slider: "notificationHistoryMax", label: "How many", min: 10, max: 200, when: "notificationHistoryEnabled" },
    { action: "Clear the history", icon: "delete_sweep", call: "clearHistory", confirm: true },
    { page: "advanced", label: "Advanced", hint: "Rules per app, on-screen indicators" }
  ], pages: { advanced: { title: "Advanced", rows: [ { custom: "NotificationRules" } ] } } },
  { id: "input", title: "Keyboard & Mouse", icon: "keyboard", rows: [] },
  { id: "beacon", title: "Beacon & Plugins", icon: "search", rows: [] },
  { id: "power", title: "Power & Battery", icon: "battery_full", rows: [] },
  { id: "lock", title: "Lock & Login", icon: "lock", rows: [] },
  { id: "security", title: "Privacy & Security", icon: "shield", blurb: "The firewall, Secure Boot, and what programs may do", rows: [
    { group: "Firewall" }, { custom: "Firewall", label: "Firewall" },
    { group: "Secure Boot" }, { custom: "SecureBoot", label: "Secure Boot" },
    { group: "AppArmor" }, { custom: "AppArmor", label: "AppArmor" },
    { group: "Docker" }, { custom: "DockerSudo", label: "Docker" }
  ] },
  { id: "apps", title: "Apps & Agents", icon: "apps", rows: [] },
  { id: "system", title: "System", icon: "info", blurb: "Updates, rollback, language and time", rows: [
    { group: "Updates" }, { custom: "UpdateStatus", label: "Updates" },
    { toggle: "cmd:autoUpdate", label: "Check for updates automatically" },
    { group: "Rollback" }, { custom: "Rollback", label: "Rollback" }
  ] }
];
