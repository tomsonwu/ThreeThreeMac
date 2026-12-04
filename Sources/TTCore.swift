import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

final class TTCore {
    private var db: OpaquePointer?
    private(set) var dbPath: String

    init(dbPath: String = TTSettings.datasetDBPath) {
        self.dbPath = dbPath
        openDatabase()
    }

    deinit {
        closeDatabase()
    }

    func reload(dbPath: String = TTSettings.datasetDBPath) {
        closeDatabase()
        self.dbPath = dbPath
        openDatabase()
    }

    private func openDatabase() {
        guard FileManager.default.fileExists(atPath: dbPath) else {
            db = nil
            return
        }
        if sqlite3_open_v2(dbPath, &db, SQLITE_OPEN_READONLY, nil) != SQLITE_OK {
            db = nil
        }
    }

    private func closeDatabase() {
        if let db = db {
            sqlite3_close(db)
            self.db = nil
        }
    }

    /// Split a string into individual grapheme clusters (handles HKSCS / CJK Ext B+ / Emoji cleanly)
    static func splitGraphemes(_ text: String) -> [String] {
        return text.map { String($0) }
    }

    /// Query mapped_table by numeric id (0 = punctuation, 1 = openclose, 10..999 = codes, 1000..1009 = quick-select)
    func getCodeChars(id: Int) -> [String] {
        guard let db = db else { return [] }
        let sql = "SELECT characters FROM mapped_table WHERE id = ? LIMIT 1;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_int64(stmt, 1, Int64(id))
        if sqlite3_step(stmt) == SQLITE_ROW, let cStr = sqlite3_column_text(stmt, 0) {
            let raw = String(cString: cStr)
            return Self.splitGraphemes(raw)
        }
        return []
    }

    /// Query related_candidates_table for a single character
    func getRelatedChars(char: String) -> [String] {
        guard let db = db, !char.isEmpty else { return [] }
        let sql = "SELECT candidates FROM related_candidates_table WHERE character = ? LIMIT 1;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_text(stmt, 1, char, -1, SQLITE_TRANSIENT)
        if sqlite3_step(stmt) == SQLITE_ROW, let cStr = sqlite3_column_text(stmt, 0) {
            let raw = String(cString: cStr)
            return raw.split(separator: " ").map { String($0) }
        }
        return []
    }

    /// Query word_meta for homophones (self-join on ping, ping2 match prioritized)
    func getHomophones(char: String) -> [String] {
        guard let db = db, !char.isEmpty else { return [] }
        let sql = """
        SELECT DISTINCT m2.char,
               CASE WHEN m2.ping2 = m1.ping2 THEN 0 ELSE 1 END AS priority
        FROM word_meta m1
        JOIN word_meta m2 ON m1.ping = m2.ping
        WHERE m1.char = ?
        ORDER BY priority ASC, m2.rowid ASC;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_text(stmt, 1, char, -1, SQLITE_TRANSIENT)
        var results: [String] = []
        var seen = Set<String>()
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let cStr = sqlite3_column_text(stmt, 0) {
                let ch = String(cString: cStr)
                if !ch.isEmpty && !seen.contains(ch) {
                    seen.insert(ch)
                    results.append(ch)
                }
            }
        }
        return results
    }

    /// Convert Traditional Chinese to Simplified Chinese using ts_chinese_table
    func toSimplified(_ text: String) -> String {
        guard let db = db, !text.isEmpty else { return text }
        let sql = "SELECT simplified FROM ts_chinese_table WHERE traditional = ? LIMIT 1;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return text }
        defer { sqlite3_finalize(stmt) }

        var output = ""
        for ch in text {
            let s = String(ch)
            sqlite3_reset(stmt)
            sqlite3_clear_bindings(stmt)
            sqlite3_bind_text(stmt, 1, s, -1, SQLITE_TRANSIENT)
            if sqlite3_step(stmt) == SQLITE_ROW, let cStr = sqlite3_column_text(stmt, 0) {
                output += String(cString: cStr)
            } else {
                output += s
            }
        }
        return output
    }
}
