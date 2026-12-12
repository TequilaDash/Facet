// SPDX-License-Identifier: GPL-3.0-only
//
//  PlistStore.swift
//  Direct preference edits with per-key snapshots. Never replace the entire
//  domain with a backup: other settings may have changed in the meantime.

import Foundation

enum PlistDomain: String, CaseIterable {
    case springboard = "com.apple.springboard"
    case globalPreferences = ".GlobalPreferences"
    // 以下 5 个域来自 Nugget 7.x 的 FileLocation 表，Nugget 走「Managed Preferences + 备份还原」，
    // Facet 改走用户域 `/private/var/mobile/Library/Preferences/<名>.plist`（同 hotd0g 通道，
    // 与既有 springboard / globalPreferences 的写法完全一致）。
    /// `UseFloatingTabBar`（iOS 26 浮动底栏）、`UIScreenIsCapturedValue`（录屏检测）.
    case uikit = "com.apple.UIKit"
    /// `OverrideTimeLimitEveryoneMode`（AirDrop「所有人」10 分钟限制）.
    case sharingd = "com.apple.sharingd"
    /// `BKHideAppleLogoOnLaunch` / `BKDigitizerVisualizeTouches`（开机 logo、触摸点可视化）.
    case backboardd = "com.apple.backboardd"
    /// `PlaySoundOnPaste` / `AnnounceAllPastes`.
    case pasteboard = "com.apple.Pasteboard"
    /// `EnableWakeGestureHaptic`.
    case coreMotion = "com.apple.CoreMotion"
    /// `debugGestureEnabled`（App Store 隐藏调试手势）.
    case appStore = "com.apple.AppStore"
    /// `DebugModeEnabled`（备忘录调试模式）.
    case notes = "com.apple.mobilenotes"
    /// 关 OTA：`MobileAssetServerURL-…` / `MobileAssetSUAllow*` / `MobileAssetAssetAudience`.
    /// ⚠️ 这是「一改就长期断更」的域，写之前必须让用户明确知道要还原 + 重启才恢复。
    case mobileAsset = "com.apple.MobileAsset"

    var fileName: String { rawValue + ".plist" }
}

enum PlistStoreError: LocalizedError {
    case io(String)
    var errorDescription: String? {
        switch self {
        case .io(let s): return L("Read/write failed: ") + s
        }
    }
}

final class PlistStore {
    static let shared = PlistStore()

    let accessMethod = "hotd0g · Library/Preferences"
    private let recordKey = "Facet.prefs.written.v1"

    // MARK: - Keys Facet has written (for restore)

    private func recordedKeys(_ domain: PlistDomain) -> [String] {
        let map = UserDefaults.standard.dictionary(forKey: recordKey) as? [String: [String]] ?? [:]
        return map[domain.rawValue] ?? []
    }

    private func snapshotURL(_ domain: PlistDomain) -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Facet/PreferenceBackups")
            .appendingPathComponent(domain.fileName)
    }

    /// An empty array records an originally absent key. A single element preserves
    /// its exact plist value, including an explicit false or an empty collection.
    private func originals(_ domain: PlistDomain) throws -> [String: [Any]] {
        let url = snapshotURL(domain)
        guard let data = try StoredFile.readIfPresent(url) else {
            return [:]
        }
        guard let values = try StoredFile.dictionary(data, at: url) as? [String: [Any]],
              !values.isEmpty, values.values.allSatisfy({ $0.count <= 1 }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return values
    }

    private func snapshot(_ domain: PlistDomain, keys: [String], current: [String: Any]) throws {
        var saved = try originals(domain)
        let legacy = Set(recordedKeys(domain))
        for key in keys where saved[key] == nil && !legacy.contains(key) {
            saved[key] = current[key].map { [$0] } ?? []
        }
        guard !saved.isEmpty else {
            return
        }
        let url = snapshotURL(domain)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let bytes = try PropertyListSerialization.data(fromPropertyList: saved, format: .binary, options: 0)
        try bytes.write(to: url, options: .atomic)
    }

    private func clearRecorded(_ domain: PlistDomain) {
        var map = UserDefaults.standard.dictionary(forKey: recordKey) as? [String: [String]] ?? [:]
        map.removeValue(forKey: domain.rawValue)
        UserDefaults.standard.set(map, forKey: recordKey)
    }

    // MARK: - Direct system plist I/O via hotd0g

    /// Reads the real system preference file under `/private/var/mobile/Library/Preferences/`.
    /// We must NOT use `CFPreferencesCopyAppValue` / `CFPreferencesSetAppValue` for
    /// `com.apple.springboard`, because iOS redirects sandboxed app-domain calls to
    /// the app's own container plist where SpringBoard never reads them.
    func value(forKey key: String, domain: PlistDomain) -> Any? {
        readDiskDictionary(domain)?[key]
    }

    /// Reads the entire preference dictionary once (avoids repeated hotd0g grants during load).
    func dictionary(for domain: PlistDomain) -> [String: Any] {
        readDiskDictionary(domain) ?? [:]
    }

    func allKeys(_ domain: PlistDomain) -> [String] {
        Array(dictionary(for: domain).keys).sorted()
    }

    private func readDiskDictionary(_ domain: PlistDomain) -> [String: Any]? {
        guard (try? Hotd0g.grant("/private/var/mobile/Library")) != nil else { return nil }
        let path = "/private/var/mobile/Library/Preferences/" + domain.fileName
        guard let data = FileManager.default.contents(atPath: path),
              let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let parsed = obj as? [String: Any] else { return nil }
        return parsed
    }

    func hasBackup(_ domain: PlistDomain) -> Bool {
        !recordedKeys(domain).isEmpty || FileManager.default.fileExists(atPath: snapshotURL(domain).path)
    }

    // MARK: - Write

    /// Applies `changes` directly to `/private/var/mobile/Library/Preferences/<domain>.plist`.
    /// Always returns `true` (direct-file write) because `cfprefsd` caches preferences in memory
    /// and requires a full device reboot to reload disk edits.
    @discardableResult
    func write(_ domain: PlistDomain, changes: [String: Any?], log: (String) -> Void) throws -> Bool {
        guard !changes.isEmpty else { return false }
        for (key, value) in changes {
            FacetLog.shared.append("[prefs] set \(key) = \(value.map { "\($0)" } ?? "<remove>") in \(domain.fileName)")
        }
        try writeFileFallback(domain, changes: changes, captureOriginals: true, log: log)
        return true
    }

    /// Writes the plist file directly after granting `/private/var/mobile/Library`.
    private func writeFileFallback(_ domain: PlistDomain, changes: [String: Any?],
                                   captureOriginals: Bool, log: (String) -> Void) throws {
        do {
            try Hotd0g.grant("/private/var/mobile/Library")
        } catch {
            throw PlistStoreError.io("Library grant failed: \(error.localizedDescription)")
        }
        let path = "/private/var/mobile/Library/Preferences/" + domain.fileName
        let url = URL(fileURLWithPath: path)
        let existing = try StoredFile.readIfPresent(url)
        var dict = try existing.map { try StoredFile.dictionary($0, at: url) } ?? [:]
        if captureOriginals {
            try snapshot(domain, keys: Array(changes.keys), current: dict)
        }
        for (key, value) in changes {
            if let value {
                dict[key] = value
            } else {
                dict.removeValue(forKey: key)
            }
        }
        guard let data = try? PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0) else {
            throw PlistStoreError.io("could not encode \(domain.fileName)")
        }
        do {
            if FileManager.default.fileExists(atPath: path) {
                try data.write(to: url)
            } else {
                // Nugget 里有一批键落在**本来不存在**的域文件上（com.apple.UIKit、com.apple.sharingd、
                // com.apple.backboardd…）。Foundation 的原子写入靠「临时文件 + rename」，而沙盒扩展
                // 只覆盖目标路径本身，rename 会失败；改走 hotd0g 的 O_CREAT 原地写入（先授目录）.
                try Hotd0g.writeCreating(path, data)
            }
        } catch {
            throw PlistStoreError.io("\(domain.fileName) is not writable: \(error.localizedDescription)")
        }
        guard try Data(contentsOf: url) == data else {
            throw PlistStoreError.io("verification failed: \(domain.fileName)")
        }
        FacetLog.shared.append("[prefs] wrote \(changes.count) key(s) directly to \(domain.fileName) — reboot required")
        log("wrote \(changes.count) key(s) directly to \(domain.fileName) (reboot required)")
    }

    // MARK: - Restore

    /// Legacy installations recorded key names only. Preserve their removal
    /// behavior and restore exact pre-edit values for newly tracked keys.
    @discardableResult
    func restore(_ domain: PlistDomain, log: (String) -> Void) throws -> Bool {
        let saved = try originals(domain)
        var changes: [String: Any?] = [:]
        for key in recordedKeys(domain) {
            changes.updateValue(nil, forKey: key)
        }
        for (key, values) in saved {
            changes.updateValue(values.first, forKey: key)
        }
        guard !changes.isEmpty else {
            return false
        }
        try writeFileFallback(domain, changes: changes, captureOriginals: false, log: log)
        if !saved.isEmpty {
            try FileManager.default.removeItem(at: snapshotURL(domain))
        }
        clearRecorded(domain)
        return true
    }

    // MARK: - Diagnostics

    func diagnostics() -> String {
        var lines: [String] = ["access: \(accessMethod)"]
        for domain in PlistDomain.allCases {
            let saved = (try? originals(domain)) ?? [:]
            let recorded = Set(recordedKeys(domain)).union(saved.keys).sorted()
            lines.append("\(domain.rawValue): written=\(recorded.count)")
            var sample: [String] = []
            for key in recorded.prefix(6) {
                if let v = value(forKey: key, domain: domain) { sample.append("\(key)=\(v)") }
            }
            if !sample.isEmpty { lines.append("   " + sample.joined(separator: ", ")) }
        }
        return lines.joined(separator: "\n")
    }
}
