import Foundation

struct TTOutputAction {
    let text: String
    let moveLeft: Bool
}

enum TTGridButtonContent {
    case homeIcon(index: Int)                  // Row 0 (0..8)
    case subIcon(row: Int, col: Int)           // Rows 1..9 (0..8)
    case candidate(text: String, cornerIndex: Int)
    case empty
}

protocol TTStateMachineDelegate: AnyObject {
    func stateDidUpdate()
    func stateDidEmitOutput(_ action: TTOutputAction)
}

final class TTStateMachine {
    static let cancelInput = 10

    let core: TTCore
    let freq: TTFreq
    let settings: TTSettings
    weak var delegate: TTStateMachineDelegate?

    private(set) var currCode: String = ""
    private(set) var selectMode: Bool = false
    private(set) var selectWords: [String] = []
    private(set) var currPage: Int = 0
    private(set) var homo: Bool = false
    private(set) var afterHomo: Bool = false
    private(set) var openclose: Bool = false
    private(set) var lastWord: String = ""
    private(set) var prevTypedWord: String = ""

    // macOS IMK-safe long-press state (driven by keyDown isARepeat, never blocks waiting for keyUp)
    private enum LongPressContext {
        case homeZero
        case homeDigit
        case homeCancel
    }
    private var lpInput: Int?
    private var lpContext: LongPressContext?
    private var lpStartTime: TimeInterval = 0
    private var lpTriggered: Bool = false

    init(core: TTCore, freq: TTFreq, settings: TTSettings = .shared) {
        self.core = core
        self.freq = freq
        self.settings = settings
    }

    var totalPages: Int {
        guard !selectWords.isEmpty else { return 0 }
        return (selectWords.count + 8) / 9
    }

    var statusTitle: String {
        let scTag = settings.scOutput ? " [簡]" : ""
        if !settings.active { return "三三 (暫停)\(scTag)" }
        if openclose { return "開關符號 (\(currPage + 1)/\(max(1, totalPages)))\(scTag)" }
        if homo { return "同音字模式\(scTag)" }
        if afterHomo { return "同音 (\(currPage + 1)/\(max(1, totalPages)))\(scTag)" }
        if selectMode { return "選字 (\(currPage + 1)/\(max(1, totalPages)))\(scTag)" }
        if !currCode.isEmpty { return "碼: \(currCode)\(scTag)" }
        return "三三\(scTag)"
    }

    /// Returns content for buttons 1..9 (index 0..8)
    func buttonContent(forNumber num: Int) -> TTGridButtonContent {
        guard num >= 1 && num <= 9 else { return .empty }
        let idx = num - 1

        if selectMode {
            let wordIdx = currPage * 9 + idx
            if wordIdx < selectWords.count {
                let ch = selectWords[wordIdx]
                if ch == "*" {
                    return .empty
                }
                return .candidate(text: ch, cornerIndex: idx)
            }
            return .empty
        }

        if currCode.count == 1, let firstDigit = Int(currCode), firstDigit >= 1 && firstDigit <= 9 {
            return .subIcon(row: firstDigit, col: idx)
        }

        return .homeIcon(index: idx)
    }

    // MARK: - Key Events

    func keyDown(input: Int, isRepeat: Bool = false) {
        if isRepeat {
            if settings.longPressEnabled,
               !lpTriggered,
               lpInput == input,
               let ctx = lpContext,
               Date().timeIntervalSinceReferenceDate - lpStartTime >= 0.35 {
                lpTriggered = true
                switch ctx {
                case .homeZero:
                    selectMode = false
                    currCode = ""
                    commandInput(.openclose)
                case .homeDigit:
                    commandInput(.prev)
                case .homeCancel:
                    commandInput(.relate)
                }
            }
            // Swallow auto-repeat when longPressEnabled is on
            if settings.longPressEnabled {
                return
            }
        }

        // Fresh key press
        lpInput = input
        lpContext = nil
        lpTriggered = false
        lpStartTime = Date().timeIntervalSinceReferenceDate

        if selectMode {
            if input >= 1 && input <= 9 {
                selectWord(slotIndex: input - 1)
                return
            } else if input == 0 {
                nextPage()
                return
            } else if input == Self.cancelInput {
                resetToHome()
                return
            }
        }

        // Not in selectMode
        if input == Self.cancelInput {
            if currCode.isEmpty {
                // At Home: "." opens punctuation table in default page-1 order; long-press opens openclose pairs
                lpContext = .homeZero
                let page1 = ["！", "：", "；", "。", "，", "、", "—", "？", "其他"]
                let page1Set = Set(page1)
                let dbChars = core.getCodeChars(id: 0).filter { !page1Set.contains($0) && $0 != "*" }
                let fullPunct = page1 + dbChars
                startSelectWord(fullPunct, useFreqSort: false)
            } else {
                currCode = ""
                delegate?.stateDidUpdate()
            }
            return
        }

        if input == 0 {
            if currCode.isEmpty {
                // At Home: "0 / M" opens related candidates (選字)
                lpContext = .homeCancel
                commandInput(.relate)
                return
            } else {
                appendCodeDigit(0)
                return
            }
        }

        if input >= 1 && input <= 9 {
            let wasEmpty = currCode.isEmpty
            appendCodeDigit(input)
            if wasEmpty {
                lpContext = .homeDigit
            }
        }
    }

    func keyUp(input: Int) {
        if lpInput == input {
            lpInput = nil
            lpContext = nil
            lpTriggered = false
        }
    }

    func longPressFlush() {
        lpInput = nil
        lpContext = nil
        lpTriggered = false
    }

    func commandInput(_ cmd: TTCommand) {
        switch cmd {
        case .relate:
            guard !lastWord.isEmpty else { return }
            let base = core.getRelatedChars(char: lastWord)
            let list = settings.freqSortEnabled
                ? freq.getRelateList(base: base, prevWord: lastWord)
                : base
            if !list.isEmpty {
                homo = false
                afterHomo = false
                openclose = false
                startSelectWord(list, useFreqSort: false)
            }

        case .prev:
            if selectMode {
                if currPage > 0 {
                    currPage -= 1
                    delegate?.stateDidUpdate()
                }
            } else if currCode.isEmpty {
                let chars = core.getCodeChars(id: 1000)
                if !chars.isEmpty {
                    startSelectWord(chars, useFreqSort: settings.freqSortEnabled)
                }
            } else if currCode.count == 1, let d = Int(currCode), d >= 1 && d <= 9 {
                let chars = core.getCodeChars(id: 1000 + d)
                if !chars.isEmpty {
                    currCode = ""
                    startSelectWord(chars, useFreqSort: settings.freqSortEnabled)
                }
            }

        case .homo:
            homo.toggle()
            delegate?.stateDidUpdate()

        case .openclose:
            let chars = core.getCodeChars(id: 1)
            if !chars.isEmpty {
                var pairs: [String] = []
                var i = 0
                while i + 1 < chars.count {
                    pairs.append(chars[i] + chars[i + 1])
                    i += 2
                }
                if !pairs.isEmpty {
                    openclose = true
                    homo = false
                    afterHomo = false
                    startSelectWord(pairs, useFreqSort: false)
                }
            }
        }
    }

    func resetToHome() {
        lpInput = nil
        lpContext = nil
        lpTriggered = false
        currCode = ""
        selectMode = false
        selectWords = []
        currPage = 0
        openclose = false
        afterHomo = false
        delegate?.stateDidUpdate()
    }

    // MARK: - Private Helpers

    private func appendCodeDigit(_ digit: Int) {
        currCode += "\(digit)"
        if currCode.count >= 2, let codeId = Int(currCode) {
            let chars = core.getCodeChars(id: codeId)
            if !chars.isEmpty {
                currCode = ""
                startSelectWord(chars, useFreqSort: settings.freqSortEnabled)
                return
            } else if currCode.count >= 3 {
                currCode = ""
            }
        }
        delegate?.stateDidUpdate()
    }

    private func startSelectWord(_ words: [String], useFreqSort: Bool) {
        selectWords = useFreqSort ? freq.sortByFreq(words) : words
        currPage = 0
        selectMode = true
        delegate?.stateDidUpdate()
    }

    private func nextPage() {
        guard selectMode, !selectWords.isEmpty else { return }
        if (currPage + 1) * 9 < selectWords.count {
            currPage += 1
        } else {
            currPage = 0
        }
        delegate?.stateDidUpdate()
    }

    func selectWord(slotIndex: Int) {
        let wordIdx = currPage * 9 + slotIndex
        guard selectMode, wordIdx >= 0, wordIdx < selectWords.count else { return }
        let selected = selectWords[wordIdx]
        if selected == "*" { return }
        if selected == "其他" {
            nextPage()
            return
        }

        if homo && TTFreq.isSingleWord(selected) {
            let homos = core.getHomophones(char: selected)
            if !homos.isEmpty {
                homo = false
                afterHomo = true
                startSelectWord(homos, useFreqSort: settings.freqSortEnabled)
                return
            }
        }

        let isOpenClose = openclose
        let finalOut = settings.scOutput ? core.toSimplified(selected) : selected

        if !isOpenClose && TTFreq.isSingleWord(selected) {
            freq.recordWord(selected)
            if !prevTypedWord.isEmpty {
                freq.recordPair(prev: prevTypedWord, word: selected)
            }
            prevTypedWord = selected
            lastWord = selected
        }

        delegate?.stateDidEmitOutput(TTOutputAction(text: finalOut, moveLeft: isOpenClose))
        resetToHome()
    }
}
