import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

final class TTFreq {
    static let minCount = 2

    private var db: OpaquePointer?
    private let dbPath: String

    init(dbPath: String = TTSettings.userFreqDBPath) {
        self.dbPath = dbPath
        openAndInit()
    }

    deinit {
        if let db = db {
            sqlite3_close(db)
        }
    }

    private func openAndInit() {
        if sqlite3_open(dbPath, &db) != SQLITE_OK {
            db = nil
            return
        }
        let createTables = """
        CREATE TABLE IF NOT EXISTS word_freq (
            word TEXT PRIMARY KEY,
            count INTEGER NOT NULL DEFAULT 0
        );
        CREATE TABLE IF NOT EXISTS pair_freq (
            prev TEXT NOT NULL,
            word TEXT NOT NULL,
            count INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (prev, word)
        );
        """
        sqlite3_exec(db, createTables, nil, nil, nil)
    }

    static func isSingleWord(_ text: String) -> Bool {
        return text.count == 1 && text != "*"
    }

    func recordWord(_ word: String) {
        guard let db = db, Self.isSingleWord(word) else { return }
        let sql = """
        INSERT INTO word_freq (word, count) VALUES (?, 1)
        ON CONFLICT(word) DO UPDATE SET count = count + 1;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, word, -1, SQLITE_TRANSIENT)
        sqlite3_step(stmt)
    }

    func recordPair(prev: String, word: String) {
        guard let db = db, Self.isSingleWord(prev), Self.isSingleWord(word) else { return }
        let sql = """
        INSERT INTO pair_freq (prev, word, count) VALUES (?, ?, 1)
        ON CONFLICT(prev, word) DO UPDATE SET count = count + 1;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, prev, -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(stmt, 2, word, -1, SQLITE_TRANSIENT)
        sqlite3_step(stmt)
    }

    func getWordCounts(for words: [String]) -> [String: Int] {
        guard let db = db, !words.isEmpty else { return [:] }
        var result: [String: Int] = [:]
        let sql = "SELECT count FROM word_freq WHERE word = ? AND count > ? LIMIT 1;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [:] }
        defer { sqlite3_finalize(stmt) }

        for w in Set(words) where Self.isSingleWord(w) {
            sqlite3_reset(stmt)
            sqlite3_clear_bindings(stmt)
            sqlite3_bind_text(stmt, 1, w, -1, SQLITE_TRANSIENT)
            sqlite3_bind_int(stmt, 2, Int32(Self.minCount))
            if sqlite3_step(stmt) == SQLITE_ROW {
                result[w] = Int(sqlite3_column_int(stmt, 0))
            }
        }
        return result
    }

    func getFrequentPairs(prev: String) -> [String] {
        guard let db = db, Self.isSingleWord(prev) else { return [] }
        let sql = """
        SELECT word FROM pair_freq
        WHERE prev = ? AND count > ?
        ORDER BY count DESC;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_text(stmt, 1, prev, -1, SQLITE_TRANSIENT)
        sqlite3_bind_int(stmt, 2, Int32(Self.minCount))

        var words: [String] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let cStr = sqlite3_column_text(stmt, 0) {
                words.append(String(cString: cStr))
            }
        }
        return words
    }

    /// Sort candidate list: Page 1 (0..<9) is untouched; Page 2+ promotes frequent words (>2) while keeping "*" placeholders fixed
    func sortByFreq(_ words: [String]) -> [String] {
        guard words.count > 9 else { return words }
        let page1 = Array(words.prefix(9))
        let rest = Array(words.dropFirst(9))

        let counts = getWordCounts(for: rest)
        if counts.isEmpty { return words }

        // Collect non-"*" items from Page 2+
        let nonPlaceholders = rest.enumerated().filter { $0.element != "*" }
        let sortedNonPlaceholders = nonPlaceholders.sorted { a, b in
            let ca = counts[a.element] ?? 0
            let cb = counts[b.element] ?? 0
            if ca != cb { return ca > cb }
            return a.offset < b.offset
        }.map { $0.element }

        // Put sorted items back into non-"*" slots
        var rebuiltRest = rest
        var idx = 0
        for i in 0..<rebuiltRest.count where rebuiltRest[i] != "*" {
            rebuiltRest[i] = sortedNonPlaceholders[idx]
            idx += 1
        }
        return page1 + rebuiltRest
    }

    /// Build related candidates list: frequent pairs (>2) go first (even Page 1 & even if not in base), then base items
    func getRelateList(base: [String], prevWord: String) -> [String] {
        let freqPairs = getFrequentPairs(prev: prevWord)
        if freqPairs.isEmpty { return base }

        var result: [String] = []
        var seen = Set<String>()
        for w in freqPairs {
            if !seen.contains(w) {
                seen.insert(w)
                result.append(w)
            }
        }
        for w in base {
            if w == "*" {
                result.append("*")
            } else if !seen.contains(w) {
                seen.insert(w)
                result.append(w)
            }
        }
        return result
    }

    func clearAll() {
        guard let db = db else { return }
        sqlite3_exec(db, "DELETE FROM word_freq; DELETE FROM pair_freq;", nil, nil, nil)
    }
}
