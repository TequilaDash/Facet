# Changelog

English | [简体中文](CHANGELOG_ZH-CN.md)

## [0.2.0] - 2026-12-13

### Added

- **Developer / internal options**: iPad-style keyboard flick (iOS 26+), Notes debug mode, iMessage / IDS / FaceTime diagnostics, and announce every paste.
- **Screen Capture**: keep the hardware-button hint droplets in screenshots.
- **Risky**: block OTA updates — writes the seven MobileAsset keys (every update channel repointed at a tvOS developer seed, plus the pinned asset audience), so Software Update finds nothing. Shown in red with its own group because it needs a reboot and keeps updates off until you switch it back.

### Changed

- `SBTweak` gained `values` (multi-key writes — Nugget's `AdvancedPlistTweak`) and `risky`; `PlistDomain` gained `com.apple.MobileAsset`. The 7 existing domains and the boolean path are untouched.

## [0.1.9] - 2026-12-12

### Fixed

- **Screen recording bypass is no longer version-gated**: 0.1.8 hid the toggle above iOS 18 on the assumption that the key had stopped being honored. That assumption was wrong — Nugget's removal between 6.2 and 7.x was an undocumented experiment being silently dropped, not the key dying. The switch now shows on every supported iOS version.

## [0.1.8] - 2026-12-12

### Added

- **Liquid Glass (iOS 26)**: new group with 8 switches taken from Nugget 7.4.1 — disable the Solarium renderer, ignore the linked-on check, force the fallback renderer, and turn off the glass clock / glass dock / specular highlights / outer refraction / HDR in glass.
- **Bypass screen recording detection**: writes `UIScreenIsCapturedValue = false` into `com.apple.UIKit`, so apps that check `UIScreen.isCaptured()` believe nothing is being captured. Nugget shipped it in 6.2 and deleted it in 7.x without documenting either step.
- **AirDrop**: remove the 10-minute limit on "Everyone" (`OverrideTimeLimitEveryoneMode` in `com.apple.sharingd`).
- **iOS 26**: keep the classic full-width bottom tab bar instead of the floating pill (`UseFloatingTabBar = false`).
- **Developer**: App Store debug gesture, hide the Apple logo while booting, visualize touch points, play a sound on paste.

### Fixed

- **Version number**: `MARKETING_VERSION` had stayed at 0.1.5 since the 0.1.6 release, so the 0.1.6 / 0.1.7 IPAs reported 0.1.5 inside the bundle. Bumped to 0.1.8.
- **Version number, again**: the version lives in **two** places — `project.yml` (the xcodegen spec) and `Facet.xcodeproj/project.pbxproj` (what CI actually builds). CI never runs xcodegen, so only the pbxproj copy reaches the IPA; both were bumped to 0.1.8.
- **New preference domains**: a key whose domain file does not exist yet is now created in place through hotd0g (`O_CREAT`) instead of failing on Foundation's temp-file + rename, which the sandbox extension does not cover.

## [0.1.7] - 2026-12-12

### Added

- **Status Bar (iOS 27+)**: added cellular **Network type** selector (`5G`, `5GA`, `5G+`, `5G UW`, `5G UC`, `5GE`, `4G`, `LTE`, `LTE-A`, `LTE+`, `3G`, `EDGE`, `GPRS`, `1x`, `Satellite`, `None`), defaulting to `5G` so the 5G/4G indicator no longer disappears when overriding the carrier name.
- **Status Bar (iOS 27+)**: added **Hide Bluetooth** toggle (`STStatusBarDataBluetoothEntry`).

## [0.1.6] - 2026-12-12

### Fixed

- **Status Bar Restore**: always remove `StatusBarOverrides.archive` and `statusBarOverrides` directly (with read-back verification) instead of writing back a potentially stale backup from a previous install/re-sign, and keep the restore button always visible.
- **Disclaimer**: strengthened the first-run risk warning to explicitly call out device backup, Recovery Mode / bootloop risk, and user responsibility.

## [0.1.5] - 2026-12-12

### Fixed

- **Status Bar (iOS 27+)**: encode `locationEntry`, `quietModeEntry`, and `ringerSilenceEntry` with their exact `SystemStatus` subclasses (`STStatusBarDataLocationEntry`, `STStatusBarDataQuietModeEntry`, `STStatusBarDataBoolEntry`) instead of base `STStatusBarDataEntry`, preventing SpringBoard crash-loops when hiding those icons.
- **Backup & Restore**: validate backups before restore, preserve original preference values (#3), and restore the original status bar archive when turning off the last hidden icon (#4).

## [0.1.4] - 2026-12-12

### Added

- **Status Bar**: hide VPN, Location, Rotation Lock, Alarm, Silent Bell, and Focus icons on iOS 27+.

## [0.1.3] - 2026-12-12

### Fixed

- **Status Bar**: decode binary `StatusBarOverrides.archive` carrier names in diagnostics and allow reapplying saved carrier overrides after upgrading (#2).
- **Wallet Card Face**: keep the crop centered on the same point when resizing the preview window and constrain the busy overlay width (#1).

## [0.1.2] - 2026-12-12

### Fixed

- **Status Bar (iOS 27+)**: fix `StatusBarOverrides.archive` integer field encoding (`displayRawValue`, `saverModeActive`, `prominentlyShowsDetailString`) so carrier name, battery, and Wi-Fi overrides unarchive cleanly on iOS 27.

## [0.1.1] - 2026-12-12

### Added

- **Custom App Icons**: replace Home Screen app icons with square drag & pinch-to-zoom crop, automatic in-place hiding of original icons, and single or full layout restore.

## [0.1.0] - 2026-12-12

Initial public release of **Facet**.

### Added

- **Wallet Card Face**: list `.pkpass` artwork, card detail page with backup history and one-tap original restore, and interactive drag/pinch-to-zoom crop (`1536×969`) with automatic cache invalidation.
- **Status Bar**: override carrier name (dual-SIM), cellular bars, clock text, battery percentage, and Wi-Fi bars via `StatusBarOverrides.archive` (iOS 27+) or `statusBarOverrides` (iOS 16–26), with iOS 27 restore-reboot protection.
- **SpringBoard / Global Preferences**: `.GlobalPreferences.plist` toggles (build version in status bar, freeze Clock second hand, Metal HUD, accessory developer mode) with NeoSpring refresh.
- **Call Recording Tones**: silent replacement for call recording disclosure tones with automatic backup and restore.
- **NeoSpring**: built-in WebKit-based SpringBoard refresh.
- **Localization**: English, Simplified Chinese, and Traditional Chinese.
- **Diagnostics**: built-in log viewer and signing/channel diagnostics.
