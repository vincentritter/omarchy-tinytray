# Changelog

## 1.3.0 — 2026-11-30

### Added

- Urgent chevron coloring, tooltip details, and dropdown dot or count badges (`1`–`99+`) when hosted bar widgets need attention, alongside drawer apps.
- **Highlight notifications** setting to keep the chevron neutral and hide dropdown notification badges.

### Fixed

- Qualified `Commons.Color` across QML files to avoid Qt 6.12 `QtQuick.Color` shadowing.
- Set `Text.PlainText` on tray menu item labels and submenu headers so app-provided menu text is never parsed as rich text.

## 1.2.0 — 2026-11-28

- Added **Open as dropdown** mode to show hosted widgets and drawer apps in a minimal dropdown instead of sliding out on the bar.
- Added **Monochrome app icons** setting to desaturate full-color tray app icons to match the bar.
- Added urgent dots on tray app icons that need attention, polished drawer motion and sizing, and placed dropdown widget tooltips below the icon.

## 1.1.0 — 2026-11-28

- Added **Expand on hover** setting so the drawer can stay shut until clicked (with right-click opening the manage menu).
- Added a short delay before opening on hover and a brief grace period before closing, plus urgent chevron coloring and tooltip naming for drawer apps that need attention.
- Centered the dot and caret chevrons on Omarchy 4.5.

## 1.0.0 — 2026-09-18

- Initial release: hover drawer replacing `omarchy.tray` with hosted bar widgets (Bluetooth, Network, and Display by default), app icon pinning and hiding, chevron picker, and automatic restore of hosted widgets on removal.
