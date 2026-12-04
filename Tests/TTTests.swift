import Foundation
import SQLite3

func assertTrue(_ cond: Bool, _ msg: String) {
    if !cond {
        fputs("FAIL: \(msg)\n", stderr)
        exit(1)
    }
}

final class TestDelegate: TTStateMachineDelegate {
    var outputs: [TTOutputAction] = []
    var updateCount = 0
    func stateDidUpdate() { updateCount += 1 }
    func stateDidEmitOutput(_ action: TTOutputAction) { outputs.append(action) }
}

func setupTestDB(at path: String) {
    var db: OpaquePointer?
    sqlite3_open(path, &db)
    let sql = """
    CREATE TABLE mapped_table (id INTEGER PRIMARY KEY, characters TEXT, weight INTEGER DEFAULT 0);
    CREATE TABLE related_candidates_table (character TEXT PRIMARY KEY, candidates TEXT);
    CREATE TABLE word_meta (ping TEXT, ping2 TEXT, char TEXT, sc TEXT);
    CREATE TABLE ts_chinese_table (traditional TEXT PRIMARY KEY, simplified TEXT);

    INSERT INTO mapped_table VALUES (0, '，。、？！：；「」', 0);
    INSERT INTO mapped_table VALUES (1, '「」（）『』【】', 0);
    INSERT INTO mapped_table VALUES (53, '一二三*四五六七八九十百', 0);
    INSERT INTO mapped_table VALUES (1000, '的是一', 0);
    INSERT INTO related_candidates_table VALUES ('中', '國 心 文 華');
    INSERT INTO word_meta VALUES ('ping1', 'tone1', '中', '中');
    INSERT INTO word_meta VALUES ('ping1', 'tone1', '忠', '忠');
    INSERT INTO word_meta VALUES ('ping1', 'tone2', '重', '重');
    INSERT INTO ts_chinese_table VALUES ('國', '国');
    """
    sqlite3_exec(db, sql, nil, nil, nil)
    sqlite3_close(db)
}

@main
struct TTTests {
    static func main() {
        let tmpDir = NSTemporaryDirectory() + "tt_test_\(UUID().uuidString)"
        try! FileManager.default.createDirectory(atPath: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: tmpDir) }

        let datasetPath = tmpDir + "/dataset.db"
        let freqPath = tmpDir + "/user_freq.db"
        setupTestDB(at: datasetPath)

        let core = TTCore(dbPath: datasetPath)
        let freq = TTFreq(dbPath: freqPath)
        let settings = TTSettings.shared
        settings.longPressEnabled = false
        settings.freqSortEnabled = true
        settings.scOutput = false

        // 1. Test TTCore queries & "*" placeholder
        let chars53 = core.getCodeChars(id: 53)
        assertTrue(chars53.count == 12, "Expected 12 chars for code 53, got \(chars53.count)")
        assertTrue(chars53[3] == "*", "Slot 4 should be * placeholder")

        // 2. Test homophones sorting (ping2 match first)
        let homos = core.getHomophones(char: "中")
        assertTrue(homos.prefix(2) == ["中", "忠"] && homos.contains("重"), "Homophones order check failed: \(homos)")

        // 3. Test TTFreq Page 1 protection & "*" slot preservation
        for _ in 0..<4 { freq.recordWord("百") } // count = 4 > 2, originally on Page 2
        let sorted = freq.sortByFreq(chars53)
        assertTrue(Array(sorted.prefix(9)) == Array(chars53.prefix(9)), "Page 1 must remain untouched")
        assertTrue(sorted[3] == "*", "Placeholder * must stay at index 3")
        assertTrue(sorted[9] == "百", "Frequent word '百' should be promoted to start of Page 2")

        // 4. Test pair_freq promotion in getRelateList (even Page 1 & new word)
        for _ in 0..<3 { freq.recordPair(prev: "中", word: "秋") }
        let related = freq.getRelateList(base: core.getRelatedChars(char: "中"), prevWord: "中")
        assertTrue(related.first == "秋", "Frequent pair '秋' should be first in relate list")

        // 5. Test SQL single-quote safety
        let quoteRel = core.getRelatedChars(char: "'")
        assertTrue(quoteRel.isEmpty, "Single quote query should not crash")

        // 6. Test StateMachine code input, selection, and openclose
        let sm = TTStateMachine(core: core, freq: freq, settings: settings)
        let del = TestDelegate()
        sm.delegate = del

        sm.keyDown(input: 5)
        assertTrue(sm.currCode == "5" && !sm.selectMode, "Should be in code '5'")
        sm.keyDown(input: 3)
        assertTrue(sm.selectMode && sm.currCode.isEmpty, "Should enter selectMode for 53")
        sm.keyDown(input: 4) // '*' placeholder -> should do nothing
        assertTrue(sm.selectMode && del.outputs.isEmpty, "Pressing '*' slot should do nothing")
        sm.keyDown(input: 1) // '一'
        assertTrue(!sm.selectMode && del.outputs.last?.text == "一", "Should emit '一'")

        // 7. Test openclose
        sm.commandInput(.openclose)
        assertTrue(sm.selectMode && sm.openclose, "Should enter openclose mode")
        sm.keyDown(input: 1) // 「」
        assertTrue(del.outputs.last?.text == "「」" && del.outputs.last?.moveLeft == true, "Should emit 「」 with moveLeft")

        // 8. Test Simplified Chinese output
        settings.scOutput = true
        assertTrue(core.toSimplified("國") == "国", "Should convert 國 -> 国")

        print("ALL TESTS PASSED!")
    }
}
