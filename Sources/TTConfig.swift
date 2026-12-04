import Foundation

enum TTInputMode: Int, CaseIterable {
    case numpad = 0
    case topRowNumbers = 1
    case altKeys = 2

    var displayName: String {
        switch self {
        case .numpad: return "Numpad 九宮格模式"
        case .topRowNumbers: return "主鍵盤數字鍵 (0-9) 模式"
        case .altKeys: return "筆電右手九宮格模式 (789/uio/jkl/m)"
        }
    }
}

enum TTCommand {
    case relate     // +
    case prev       // -
    case homo       // *
    case openclose  // /
}

final class TTSettings {
    static let shared = TTSettings()

    var boxSize: CGFloat = 72
    var windowX: CGFloat = -1
    var windowY: CGFloat = -1
    var scOutput: Bool = false
    var inputMode: TTInputMode = .altKeys
    var longPressEnabled: Bool = true
    var freqSortEnabled: Bool = true
    var capsLockMoveEnabled: Bool = true
    var active: Bool = true

    // Default AltKeys (macOS keyCodes, customizable in tt_settings.ini)
    // Standard left-hand / right-hand laptop layout:
    // 7 8 9 -> q w e (12, 13, 14)
    // 4 5 6 -> a s d (0, 1, 2)
    // 1 2 3 -> z x c (6, 7, 8)
    // 0     -> m (46)
    // .     -> b (11)
    // +     -> g (5)   (relate)
    // -     -> f (3)   (prev / shortcut)
    // *     -> r (15)  (homo)
    // /     -> t (17)  (openclose)
    var altKeyMap: [UInt16: Int] = [
        46: 0,  // m -> 0
        29: 0,  // 0 -> 0
        38: 1,  // j -> 1
        40: 2,  // k -> 2
        37: 3,  // l -> 3
        32: 4,  // u -> 4
        34: 5,  // i -> 5
        31: 6,  // o -> 6
        26: 7,  // 7 -> 7
        28: 8,  // 8 -> 8
        25: 9,  // 9 -> 9
        47: 10, // . -> cancel
        43: 10  // , -> cancel
    ]

    var altCmdMap: [UInt16: TTCommand] = [
        41: .relate,    // ;
        24: .relate,    // =
        35: .prev,      // p
        27: .prev,      // -
        39: .homo,      // '
        44: .openclose  // /
    ]

    static var appSupportDir: URL {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("ThreeThree", isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static var settingsFileURL: URL {
        appSupportDir.appendingPathComponent("tt_settings.ini")
    }

    static var datasetDBPath: String {
        let userFile = appSupportDir.appendingPathComponent("dataset.db")
        if FileManager.default.fileExists(atPath: userFile.path) {
            return userFile.path
        }
        if let bundled = Bundle.main.path(forResource: "dataset", ofType: "db", inDirectory: "files") {
            return bundled
        }
        return userFile.path
    }

    static var userFreqDBPath: String {
        appSupportDir.appendingPathComponent("user_freq.db").path
    }

    static var spriteSheetPath: String? {
        let userImg = appSupportDir.appendingPathComponent("default90.png")
        if FileManager.default.fileExists(atPath: userImg.path) {
            return userImg.path
        }
        return Bundle.main.path(forResource: "default90", ofType: "png", inDirectory: "files")
    }

    private init() {
        ensureDefaultAssetsInAppSupport()
        load()
    }

    func ensureDefaultAssetsInAppSupport() {
        let fm = FileManager.default
        let dir = Self.appSupportDir
        for (name, ext) in [("dataset", "db"), ("default90", "png")] {
            let dest = dir.appendingPathComponent("\(name).\(ext)")
            guard let src = Bundle.main.path(forResource: name, ofType: ext, inDirectory: "files") else { continue }
            let srcSize = (try? fm.attributesOfItem(atPath: src)[.size] as? Int) ?? 0
            let destSize = (try? fm.attributesOfItem(atPath: dest.path)[.size] as? Int) ?? 0
            if !fm.fileExists(atPath: dest.path) || (destSize < 30_000 && srcSize > 30_000) {
                try? fm.removeItem(atPath: dest.path)
                try? fm.copyItem(atPath: src, toPath: dest.path)
            }
        }
    }

    func load() {
        let url = Self.settingsFileURL
        guard FileManager.default.fileExists(atPath: url.path),
              let content = try? String(contentsOf: url, encoding: .utf8) else {
            save()
            return
        }

        var section = ""
        for rawLine in content.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix(";") || line.hasPrefix("#") { continue }
            if line.hasPrefix("[") && line.hasSuffix("]") {
                section = String(line.dropFirst().dropLast())
                continue
            }
            let parts = line.split(separator: "=", maxSplits: 1).map {
                String($0).trimmingCharacters(in: .whitespaces)
            }
            guard parts.count == 2 else { continue }
            let key = parts[0]
            let val = parts[1]

            switch section {
            case "Window":
                if key == "Left", let d = Double(val) { windowX = CGFloat(d) }
                if key == "Top", let d = Double(val) { windowY = CGFloat(d) }
                if key == "BoxSize", let d = Double(val), d >= 32 && d <= 200 { boxSize = CGFloat(d) }
            case "system":
                if key == "sc_output" { scOutput = (val == "1") }
                if key == "input_mode", let m = Int(val), let mode = TTInputMode(rawValue: m) { inputMode = mode }
                if key == "long_press" { longPressEnabled = (val == "1") }
                if key == "freq_sort" { freqSortEnabled = (val == "1") }
                if key == "caps_lock_move" { capsLockMoveEnabled = (val == "1") }
            default:
                break
            }
        }
    }

    func save() {
        let text = """
        [Window]
        Left=\(Int(windowX))
        Top=\(Int(windowY))
        BoxSize=\(Int(boxSize))

        [system]
        sc_output=\(scOutput ? 1 : 0)
        input_mode=\(inputMode.rawValue)
        long_press=\(longPressEnabled ? 1 : 0)
        freq_sort=\(freqSortEnabled ? 1 : 0)
        caps_lock_move=\(capsLockMoveEnabled ? 1 : 0)
        """
        try? text.write(to: Self.settingsFileURL, atomically: true, encoding: .utf8)
    }
}
