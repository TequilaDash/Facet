// SPDX-License-Identifier: GPL-3.0-only
//
//  SpringBoard.swift
//  Catalog of SpringBoard / global-domain preference switches and the model
//  that reads, toggles and applies them.
//
//  Key names and target domains are taken from leminlimez/Nugget's tweak_loader
//  (GPL-3.0). Nugget delivers them through the Managed Preferences domain via a
//  backup restore; Facet writes the matching user-domain preference file through
//  hotd0g instead. These are private keys: a project using one does not mean it
//  is honored on every iOS version or device.
//
//  2026-12-12 从 Nugget 6.2 / 7.4.1 补齐一批键（对照两版的 tweak_loader.py）：
//    · Liquid Glass（iOS 26 的 Solarium 管线，8 个键，7.4.1 新增）
//    · Bypass screen recording detection（`UIScreenIsCapturedValue = false`，
//      6.2 有、7.x 静默删除 —— 属未文档化实验项，键本身仍有效，不限系统版本）
//    · AirDrop「所有人」10 分钟限制（com.apple.sharingd）
//    · iOS 26 浮动底栏、App Store 调试手势、开机 Apple 标志、触摸点可视化、粘贴音效
//  其中两条要**写 false 才生效**，所以 SBTweak 多了 `onValue`；iOS 26 的玻璃键只在 26+
//  被读取，所以多了 `minIOSMajor` —— 不适用的系统上直接不显示，而不是留一个「能点但没效果」
//  的假开关。**反向的坑**：实验项被上游下线 ≠ 键失效，那种情况不能按版本砍（见 Screen Capture）。
//

import Foundation
import SwiftUI

/// One boolean preference switch. "On" writes `onValue` for the key; "off" removes it.
///
/// `onValue` 默认 `true`，但 Nugget 里有一批键是「写 `false` 才生效」——例如
/// `UIScreenIsCapturedValue`（录屏检测）和 `UseFloatingTabBar`（iOS 26 浮动底栏）。
/// 把它们硬塞进「on = true」的模型里会写成反向值，所以这里显式带一个写入值。
struct SBTweak: Identifiable {
    let key: String
    let domain: PlistDomain
    let group: String
    let titleKey: String
    let detailKey: String
    /// 开启时写入的值；关闭时删除该键（回到系统默认）.
    var onValue: Bool = true
    /// Bound with BSDefaultDomainOptionInternalOnly (0x4) in iOS 27 SpringBoardFoundation;
    /// ignored on customer builds unless internal UI is enabled.
    var internalOnly: Bool = false
    /// 只在指定系统大版本区间显示（nil = 不限）. 键是否被系统读取与版本强相关，
    /// 与其让开关「看着能开、其实无效」，不如在不适用的系统上直接不显示。
    var minIOSMajor: Int? = nil
    var maxIOSMajor: Int? = nil

    var id: String { "\(domain.rawValue)/\(key)" }
}

enum SBCatalog {
    static let groups: [String] = [
        "Liquid Glass", "Screen Capture", "Dynamic Island", "Lock Screen",
        "Power", "AirDrop", "Status Bar", "Developer",
    ]

    static let tweaks: [SBTweak] = [
        // MARK: Liquid Glass（iOS 26 起；键名取自 Nugget 7.x 的 load_liquidglass）
        //
        // Solarium 是 iOS 26 玻璃渲染管线在系统内的代号。下面这些键是 Nugget 逐个试出来的
        // 「关掉某一层玻璃」的口子；它们互不替代 —— 想彻底回到旧观感，通常要同时开
        // DisableSolarium + IgnoreLinkedOnCheck，只关一层只是少掉反射/时钟/底栏那一块。
        SBTweak(key: "com.apple.SwiftUI.DisableSolarium", domain: .globalPreferences, group: "Liquid Glass",
                titleKey: "Disable Liquid Glass (SwiftUI)",
                detailKey: "Turns off the Solarium glass renderer for SwiftUI. Apps that link against the iOS 26 SDK opt in automatically, so also enable the linked-on check override below.",
                minIOSMajor: 26),
        SBTweak(key: "com.apple.SwiftUI.IgnoreSolariumLinkedOnCheck", domain: .globalPreferences, group: "Liquid Glass",
                titleKey: "Ignore the Solarium linked-on check",
                detailKey: "Lets the switch above reach apps built against the iOS 26 SDK, which would otherwise keep the new look regardless of the setting.",
                minIOSMajor: 26),
        SBTweak(key: "SolariumForceFallback", domain: .globalPreferences, group: "Liquid Glass",
                titleKey: "Force the Liquid Glass fallback renderer",
                detailKey: "Keeps the glass language but renders it through the fallback path instead of the full Solarium pipeline.",
                minIOSMajor: 26),
        SBTweak(key: "SBDisallowGlassTime", domain: .globalPreferences, group: "Liquid Glass",
                titleKey: "Disable the glass clock",
                detailKey: "The Lock Screen and Home Screen clock stop using the Liquid Glass material.",
                minIOSMajor: 26),
        SBTweak(key: "SBDisableGlassDock", domain: .globalPreferences, group: "Liquid Glass",
                titleKey: "Disable the glass dock",
                detailKey: "The Dock background renders without the Liquid Glass material.",
                minIOSMajor: 26),
        SBTweak(key: "SBDisableSpecularEverywhereUsingLSSAssertion", domain: .globalPreferences, group: "Liquid Glass",
                titleKey: "Disable specular highlights",
                detailKey: "Removes the moving specular reflection that tracks device tilt on glass surfaces.",
                minIOSMajor: 26),
        SBTweak(key: "SolariumDisableOuterRefraction", domain: .globalPreferences, group: "Liquid Glass",
                titleKey: "Disable outer refraction",
                detailKey: "Removes the edge refraction that bends content behind glass controls.",
                minIOSMajor: 26),
        SBTweak(key: "SolariumAllowHDR", domain: .globalPreferences, group: "Liquid Glass",
                titleKey: "Disable HDR in glass",
                detailKey: "Glass surfaces stop boosting highlights into the HDR range.",
                onValue: false,
                minIOSMajor: 26),

        // MARK: Screen Capture
        //
        // Nugget 6.2 有、7.x 整段删掉了（界面项、tweak 定义、TweakID 成员全没了，README 从头到尾
        // 没提过它）。这是**未文档化的实验项**，不是「失效的旧键」—— 6.2 里它本来也只是顺手做进去的
        // 副产品，7.x 重做 UI 时被静默下线。键本身仍然有效，所以这里**不做系统版本限制**：
        // 按版本砍掉会变成一个「明明能用却看不到」的假缺口。
        SBTweak(key: "UIScreenIsCapturedValue", domain: .uikit, group: "Screen Capture",
                titleKey: "Bypass screen recording detection",
                detailKey: "Apps that check whether the screen is being recorded read this value instead of the real capture state. An undocumented experiment Nugget shipped in 6.2 and silently dropped in 7.x — the key still works, so it is not version-gated here.",
                onValue: false),

        // Dynamic Island
        SBTweak(key: "SBAlwaysShowSystemApertureInSnapshots", domain: .springboard, group: "Dynamic Island",
                titleKey: "Show Dynamic Island in screenshots",
                detailKey: "On a device with a Dynamic Island, screenshots keep showing it even with no Live Activity.",
                internalOnly: true),
        SBTweak(key: "SBSuppressDynamicIslandCompletely", domain: .springboard, group: "Dynamic Island",
                titleKey: "Hide the Dynamic Island UI",
                detailKey: "Suppresses the software Dynamic Island while using the device. The physical cutout stays.",
                internalOnly: true),
        // Lock Screen
        SBTweak(key: "SBShowAuthenticationEngineeringUI", domain: .springboard, group: "Lock Screen",
                titleKey: "Show authentication debug lines",
                detailKey: "Draws the red/green engineering indicators during Lock Screen authentication.",
                internalOnly: true),
        SBTweak(key: "SBNeverBreadcrumb", domain: .springboard, group: "Lock Screen",
                titleKey: "Hide the back-to-app breadcrumb",
                detailKey: "Removes the top-left “back to …” chip after following a link into another app."),
        SBTweak(key: "SBShowSupervisionTextOnLockScreen", domain: .springboard, group: "Lock Screen",
                titleKey: "Show supervision text on Lock Screen",
                detailKey: "Shows the device-supervision line on the Lock Screen."),
        SBTweak(key: "SBDontLockAfterCrash", domain: .springboard, group: "Lock Screen",
                titleKey: "Don’t lock after a crash",
                detailKey: "Keeps the device unlocked after a SpringBoard crash instead of returning to the Lock Screen."),
        // Power
        SBTweak(key: "SBHideACPower", domain: .springboard, group: "Power",
                titleKey: "Hide the charging banner",
                detailKey: "Hides the on-screen charging notice. Charging itself is unchanged."),
        SBTweak(key: "SBDontDimOrLockOnAC", domain: .springboard, group: "Power",
                titleKey: "Stay awake while charging",
                detailKey: "Keeps the screen from auto-dimming and locking while connected to power."),
        SBTweak(key: "SBHideLowPowerAlerts", domain: .springboard, group: "Power",
                titleKey: "Hide low power alerts",
                detailKey: "Hides the low-battery prompts. It does not turn on Low Power Mode."),
        // Status Bar
        SBTweak(key: "UIStatusBarShowBuildVersion", domain: .globalPreferences, group: "Status Bar",
                titleKey: "Show build number in the status bar",
                detailKey: "Replaces the status-bar clock area with the system build number."),
        SBTweak(key: "SBDisableClockIconSecondsHand", domain: .globalPreferences, group: "Status Bar",
                titleKey: "Freeze the Clock icon second hand",
                detailKey: "Stops the live second hand on the Clock app icon."),
        // Developer
        SBTweak(key: "MetalForceHudEnabled", domain: .globalPreferences, group: "Developer",
                titleKey: "Metal performance HUD",
                detailKey: "Forces the Metal performance overlay on apps that render with Metal."),
        SBTweak(key: "AccessoryDeveloperEnabled", domain: .globalPreferences, group: "Developer",
                titleKey: "Accessory developer mode",
                detailKey: "Enables the accessory developer options."),
        // MARK: AirDrop（Nugget 7.x 新增域 com.apple.sharingd）
        SBTweak(key: "OverrideTimeLimitEveryoneMode", domain: .sharingd, group: "AirDrop",
                titleKey: "Remove the AirDrop time limit",
                detailKey: "Keeps “Everyone” available past the 10-minute window instead of falling back to Contacts Only."),
        // MARK: iOS 26 浮动底栏（写 false 关闭）
        SBTweak(key: "UseFloatingTabBar", domain: .uikit, group: "Liquid Glass",
                titleKey: "Classic bottom tab bar",
                detailKey: "Apps built for iOS 26 keep the full-width tab bar instead of the floating pill.",
                onValue: false,
                minIOSMajor: 26),
        // MARK: 调试类（Nugget internal / backboardd）
        SBTweak(key: "debugGestureEnabled", domain: .appStore, group: "Developer",
                titleKey: "App Store debug gesture",
                detailKey: "Enables the hidden two-finger gesture that opens the debug menu in App Store."),
        SBTweak(key: "BKHideAppleLogoOnLaunch", domain: .backboardd, group: "Developer",
                titleKey: "Hide the Apple logo while booting",
                detailKey: "Shows a black screen instead of the Apple logo while backboardd starts up."),
        SBTweak(key: "BKDigitizerVisualizeTouches", domain: .backboardd, group: "Developer",
                titleKey: "Visualize touch points",
                detailKey: "Draws a dot wherever the screen is touched. Handy for screen-recording demos."),
        SBTweak(key: "PlaySoundOnPaste", domain: .pasteboard, group: "Developer",
                titleKey: "Play a sound on paste",
                detailKey: "Plays the system paste sound whenever content is pasted."),
    ]

    /// On iOS 27+, `/private/var/mobile/Library/Preferences/com.apple.springboard.plist`
    /// is unwritable from a sandboxed app and SpringBoard does not pick up its keys
    /// from `.GlobalPreferences.plist`. Hide the `.springboard` domain on iOS 27+.
    static var springboardDomainWritable: Bool {
        !ProcessInfo.processInfo.isOperatingSystemAtLeast(
            OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0))
    }

    static var majorVersion: Int {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion
    }

    /// 三层过滤：系统大版本区间（键只在特定 iOS 被读取）+ iOS 27 的 springboard 域不可写.
    static var availableTweaks: [SBTweak] {
        let major = majorVersion
        return tweaks.filter { tweak in
            if let min = tweak.minIOSMajor, major < min { return false }
            if let max = tweak.maxIOSMajor, major > max { return false }
            if !springboardDomainWritable && tweak.domain == .springboard { return false }
            return true
        }
    }

    static var availableGroups: [String] {
        let active = Set(availableTweaks.map(\.group))
        return groups.filter { active.contains($0) }
    }

    static func tweaks(in group: String) -> [SBTweak] {
        availableTweaks.filter { $0.group == group }
    }

    static func tweaks(for domain: PlistDomain) -> [SBTweak] {
        availableTweaks.filter { $0.domain == domain }
    }
}

@MainActor
final class SpringBoardModel: ObservableObject {
    /// Desired on/off state per key, seeded from disk.
    @Published var state: [String: Bool] = [:]
    @Published var busy = false
    @Published var busyTitle = ""
    @Published var log: [String] = []
    @Published var alertMessage: String?
    @Published var loaded = false
    @Published var diagnostics = ""
    /// Set when an apply succeeded, so the view can offer a NeoSpring respring.
    @Published var suggestRespring = false

    private var baseline: [String: Bool] = [:]

    var accessMethod: String { PlistStore.shared.accessMethod }
    var hasBackup: Bool { PlistDomain.allCases.contains { PlistStore.shared.hasBackup($0) } }

    var dirty: Bool { state != baseline }

    func load() async {
        guard !loaded else { return }
        let store = PlistStore.shared
        let activeDomains = Array(Set(SBCatalog.availableTweaks.map(\.domain)))
        let snapshot: [String: Bool] = await Task.detached {
            var result: [String: Bool] = [:]
            for domain in activeDomains {
                let dict = store.dictionary(for: domain)
                for tweak in SBCatalog.tweaks(for: domain) {
                    // 键存在且等于 onValue 才算开启。键不存在 ⇒ 关闭（系统默认）——
                    // 对 onValue == false 的键（录屏检测 / 浮动底栏）这一点尤其重要：
                    // 「没写过」必须是关，不能因为「不等于 true」就误判成开.
                    result[tweak.key] = (dict[tweak.key] as? Bool) == tweak.onValue
                }
            }
            return result
        }.value
        state = snapshot
        baseline = snapshot
        loaded = true
        FacetLog.shared.append("[springboard] loaded \(snapshot.count) toggles from system plists")
    }

    func apply() async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Applying changes…")
        log = []
        let collector = LineCollector(tag: "springboard")
        let desired = state
        let base = baseline
        let store = PlistStore.shared

        let result: Result<Bool, Error> = await Task.detached(priority: .userInitiated) {
            do {
                var usedFallback = false
                for domain in PlistDomain.allCases {
                    var changes: [String: Any?] = [:]
                    for tweak in SBCatalog.tweaks(for: domain) where desired[tweak.key] != base[tweak.key] {
                        // updateValue keeps an explicit nil in the dictionary; a
                        // plain subscript assignment of nil would drop the key.
                        if desired[tweak.key] == true {
                            // 写入该 tweak 自己的 onValue：多数键是 true，但录屏检测与
                            // 浮动底栏要写 false 才生效（见 SBTweak.onValue）.
                            changes.updateValue(tweak.onValue, forKey: tweak.key)
                        } else {
                            changes.updateValue(Optional<Any>.none, forKey: tweak.key)
                        }
                    }
                    if !changes.isEmpty {
                        if try store.write(domain, changes: changes, log: { collector.add($0) }) {
                            usedFallback = true
                        }
                    }
                }
                return .success(usedFallback)
            } catch {
                collector.add("❌ \(error.localizedDescription)")
                return .failure(error)
            }
        }.value

        busy = false
        log = collector.snapshot
        switch result {
        case .success(let requiresReboot):
            baseline = desired
            suggestRespring = !requiresReboot
            if requiresReboot {
                alertMessage = L("Changes written directly to disk. Reboot your device immediately without respringing — cfprefsd ignores disk writes on respring and may overwrite them.")
            } else {
                alertMessage = L("Changes written. Refresh SpringBoard to apply them.")
            }
        case .failure(let error):
            suggestRespring = false
            alertMessage = L("Failed: ") + error.localizedDescription
        }
    }

    func restoreOriginal() async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Restoring…")
        log = []
        let collector = LineCollector(tag: "springboard")
        let store = PlistStore.shared
        let result: Result<Bool, Error> = await Task.detached(priority: .userInitiated) {
            do {
                var usedFallback = false
                for domain in PlistDomain.allCases where store.hasBackup(domain) {
                    if try store.restore(domain, log: { collector.add($0) }) {
                        usedFallback = true
                    }
                }
                return .success(usedFallback)
            } catch {
                collector.add("❌ \(error.localizedDescription)")
                return .failure(error)
            }
        }.value
        busy = false
        log = collector.snapshot
        switch result {
        case .success(let requiresReboot):
            loaded = false
            await load()
            suggestRespring = !requiresReboot
            if requiresReboot {
                alertMessage = L("Original preferences restored on disk. Reboot your device immediately without respringing so cfprefsd loads the restored file.")
            } else {
                alertMessage = L("Original preferences restored. Refresh SpringBoard to apply.")
            }
        case .failure(let error):
            suggestRespring = false
            alertMessage = L("Failed: ") + error.localizedDescription
        }
    }

    func runDiagnostics() async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Running diagnostics…")
        let text = await Task.detached { PlistStore.shared.diagnostics() }.value
        diagnostics = text
        busy = false
    }
}
