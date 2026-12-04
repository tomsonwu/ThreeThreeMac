import Cocoa
import InputMethodKit
import Carbon.HIToolbox

@objc(TTInputController)
final class TTInputController: IMKInputController, TTStateMachineDelegate, TTPanelDelegate {
    private static let sharedCore = TTCore()
    private static let sharedFreq = TTFreq()
    private static let sharedSprites = SpriteSheetLoader()
    private static let sharedPanel = TTPanel()

    private lazy var stateMachine: TTStateMachine = {
        let sm = TTStateMachine(core: Self.sharedCore, freq: Self.sharedFreq)
        sm.delegate = self
        return sm
    }()

    private weak var currentClient: (any IMKTextInput)?
    private var shiftTappedAlone: Bool = false
    private var isComposing: Bool = false
    private var capsLockTimer: Timer?

    override func recognizedEvents(_ sender: Any!) -> Int {
        return Int(NSEvent.EventTypeMask.keyDown.rawValue | NSEvent.EventTypeMask.flagsChanged.rawValue)
    }

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        currentClient = sender as? any IMKTextInput
        Self.sharedPanel.gridDelegate = self
        Self.sharedPanel.render(state: stateMachine, sprites: Self.sharedSprites)
        Self.sharedPanel.orderFrontRegardless()
    }

    override func deactivateServer(_ sender: Any!) {
        capsLockTimer?.invalidate()
        capsLockTimer = nil
        clearMarkedTextIfNeeded(client: sender as? any IMKTextInput)
        stateMachine.resetToHome()
        Self.sharedPanel.orderOut(nil)
        super.deactivateServer(sender)
    }

    override func commitComposition(_ sender: Any!) {
        clearMarkedTextIfNeeded(client: sender as? any IMKTextInput)
        stateMachine.resetToHome()
    }

    private func clearMarkedTextIfNeeded(client targetClient: (any IMKTextInput)? = nil) {
        guard isComposing else { return }
        isComposing = false
        if let c = targetClient ?? currentClient ?? client() {
            c.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        }
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event = event else { return false }
        currentClient = sender as? any IMKTextInput
        let settings = TTSettings.shared

        if event.type == .flagsChanged {
            let kc = Int(event.keyCode)
            if kc == kVK_CapsLock {
                shiftTappedAlone = false
                capsLockTimer?.invalidate()
                if settings.capsLockMoveEnabled {
                    capsLockTimer = Timer.scheduledTimer(withTimeInterval: 0.30, repeats: false) { [weak self] _ in
                        guard let self = self else { return }
                        if TTSettings.shared.capsLockMoveEnabled,
                           CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(kVK_CapsLock)) {
                            self.movePanelNearCursor()
                        }
                    }
                }
                return false
            }
            if kc == kVK_Shift || kc == kVK_RightShift {
                let otherMods = event.modifierFlags.intersection([.command, .control, .option])
                if event.modifierFlags.contains(.shift) && otherMods.isEmpty {
                    shiftTappedAlone = true
                } else if !event.modifierFlags.contains(.shift) && shiftTappedAlone {
                    shiftTappedAlone = false
                    toggleActive(nil)
                    return true
                } else {
                    shiftTappedAlone = false
                }
            } else {
                shiftTappedAlone = false
            }
            return false
        }

        if event.type == .keyUp {
            if let mapped = mapKeyEvent(event) {
                if case .number(let n) = mapped {
                    stateMachine.keyUp(input: n)
                    return true
                }
            }
            return false
        }

        guard event.type == .keyDown else { return false }
        shiftTappedAlone = false

        // Mac-friendly Command + Shift shortcuts
        let flags = event.modifierFlags.intersection([.command, .shift, .control, .option])
        if flags == [.command, .shift] {
            switch Int(event.keyCode) {
            case kVK_ANSI_T:
                toggleSC(nil)
                return true
            case kVK_ANSI_P:
                Self.sharedPanel.cyclePosition()
                return true
            default:
                break
            }
        }

        // Ignore other Command / Control / Option shortcuts so Cmd+C, Cmd+V, Ctrl+Space work normally
        let mods = event.modifierFlags.intersection([.command, .control, .option])
        if !mods.isEmpty {
            return false
        }

        // Function hotkeys (F8 size, F9 position, F10 pause/resume)
        switch Int(event.keyCode) {
        case kVK_F8:
            cycleBoxSize()
            return true
        case kVK_F9:
            Self.sharedPanel.cyclePosition()
            return true
        case kVK_F10:
            settings.active.toggle()
            stateMachine.resetToHome()
            return true
        default:
            break
        }

        if !settings.active {
            return false
        }

        // Plain "[" and "]" shrink / grow panel (without Shift so { } still pass through)
        if !event.modifierFlags.contains(.shift) {
            if Int(event.keyCode) == kVK_ANSI_LeftBracket {
                panelDidAdjustSize(delta: -12)
                return true
            }
            if Int(event.keyCode) == kVK_ANSI_RightBracket {
                panelDidAdjustSize(delta: 12)
                return true
            }
        }

        guard let action = mapKeyEvent(event) else {
            // If user presses Enter/Escape while selecting, Escape cancels
            if Int(event.keyCode) == kVK_Escape && (stateMachine.selectMode || !stateMachine.currCode.isEmpty) {
                stateMachine.resetToHome()
                return true
            }
            return false
        }

        switch action {
        case .number(let n):
            stateMachine.keyDown(input: n, isRepeat: event.isARepeat)
        case .command(let cmd):
            stateMachine.longPressFlush()
            stateMachine.commandInput(cmd)
        }
        return true
    }

    private enum MappedAction {
        case number(Int)
        case command(TTCommand)
    }

    private func mapKeyEvent(_ event: NSEvent) -> MappedAction? {
        let kc = event.keyCode
        let settings = TTSettings.shared

        switch settings.inputMode {
        case .numpad:
            switch Int(kc) {
            case kVK_ANSI_Keypad0: return .number(0)
            case kVK_ANSI_Keypad1: return .number(1)
            case kVK_ANSI_Keypad2: return .number(2)
            case kVK_ANSI_Keypad3: return .number(3)
            case kVK_ANSI_Keypad4: return .number(4)
            case kVK_ANSI_Keypad5: return .number(5)
            case kVK_ANSI_Keypad6: return .number(6)
            case kVK_ANSI_Keypad7: return .number(7)
            case kVK_ANSI_Keypad8: return .number(8)
            case kVK_ANSI_Keypad9: return .number(9)
            case kVK_ANSI_KeypadDecimal: return .number(TTStateMachine.cancelInput)
            case kVK_ANSI_KeypadPlus: return .command(.relate)
            case kVK_ANSI_KeypadMinus: return .command(.prev)
            case kVK_ANSI_KeypadMultiply: return .command(.homo)
            case kVK_ANSI_KeypadDivide: return .command(.openclose)
            default:
                if let ch = event.charactersIgnoringModifiers?.lowercased() {
                    switch ch {
                    case "m", "0": return .number(0)
                    case "j": return .number(1)
                    case "k": return .number(2)
                    case "l": return .number(3)
                    case "u": return .number(4)
                    case "i": return .number(5)
                    case "o": return .number(6)
                    case "7": return .number(7)
                    case "8": return .number(8)
                    case "9": return .number(9)
                    case ".", ",": return .number(TTStateMachine.cancelInput)
                    case ";", "=", "+": return .command(.relate)
                    case "p", "-": return .command(.prev)
                    case "'", "*": return .command(.homo)
                    case "/": return .command(.openclose)
                    default: break
                    }
                }
                return nil
            }

        case .topRowNumbers:
            // Supports BOTH external numpad AND MacBook top-row 0-9 + - = [ ] \
            switch Int(kc) {
            case kVK_ANSI_0, kVK_ANSI_Keypad0: return .number(0)
            case kVK_ANSI_1, kVK_ANSI_Keypad1: return .number(1)
            case kVK_ANSI_2, kVK_ANSI_Keypad2: return .number(2)
            case kVK_ANSI_3, kVK_ANSI_Keypad3: return .number(3)
            case kVK_ANSI_4, kVK_ANSI_Keypad4: return .number(4)
            case kVK_ANSI_5, kVK_ANSI_Keypad5: return .number(5)
            case kVK_ANSI_6, kVK_ANSI_Keypad6: return .number(6)
            case kVK_ANSI_7, kVK_ANSI_Keypad7: return .number(7)
            case kVK_ANSI_8, kVK_ANSI_Keypad8: return .number(8)
            case kVK_ANSI_9, kVK_ANSI_Keypad9: return .number(9)
            case kVK_ANSI_Period, kVK_ANSI_KeypadDecimal: return .number(TTStateMachine.cancelInput)
            case kVK_ANSI_Equal, kVK_ANSI_KeypadPlus: return .command(.relate)
            case kVK_ANSI_Minus, kVK_ANSI_KeypadMinus: return .command(.prev)
            case kVK_ANSI_Quote, kVK_ANSI_KeypadMultiply: return .command(.homo)
            case kVK_ANSI_M:
                if !stateMachine.currCode.isEmpty || stateMachine.selectMode {
                    return .number(0)
                }
                return nil
            case kVK_ANSI_Slash, kVK_ANSI_KeypadDivide: return .command(.openclose)
            default:
                if let ch = event.charactersIgnoringModifiers {
                    switch ch {
                    case "0": return .number(0)
                    case "1": return .number(1)
                    case "2": return .number(2)
                    case "3": return .number(3)
                    case "4": return .number(4)
                    case "5": return .number(5)
                    case "6": return .number(6)
                    case "7": return .number(7)
                    case "8": return .number(8)
                    case "9": return .number(9)
                    case ".": return .number(TTStateMachine.cancelInput)
                    case "+", "=": return .command(.relate)
                    case "-": return .command(.prev)
                    case "*", "'": return .command(.homo)
                    case "/": return .command(.openclose)
                    default: break
                    }
                }
                return nil
            }

        case .altKeys:
            if let num = settings.altKeyMap[kc] {
                return .number(num)
            }
            if let cmd = settings.altCmdMap[kc] {
                return .command(cmd)
            }
            switch Int(kc) {
            case kVK_ANSI_Keypad0: return .number(0)
            case kVK_ANSI_Keypad1: return .number(1)
            case kVK_ANSI_Keypad2: return .number(2)
            case kVK_ANSI_Keypad3: return .number(3)
            case kVK_ANSI_Keypad4: return .number(4)
            case kVK_ANSI_Keypad5: return .number(5)
            case kVK_ANSI_Keypad6: return .number(6)
            case kVK_ANSI_Keypad7: return .number(7)
            case kVK_ANSI_Keypad8: return .number(8)
            case kVK_ANSI_Keypad9: return .number(9)
            case kVK_ANSI_KeypadDecimal: return .number(TTStateMachine.cancelInput)
            case kVK_ANSI_KeypadPlus: return .command(.relate)
            case kVK_ANSI_KeypadMinus: return .command(.prev)
            case kVK_ANSI_KeypadMultiply: return .command(.homo)
            case kVK_ANSI_KeypadDivide: return .command(.openclose)
            default: return nil
            }
        }
    }

    // MARK: - TTStateMachineDelegate

    func stateDidUpdate() {
        Self.sharedPanel.render(state: stateMachine, sprites: Self.sharedSprites)
        let activeClient = currentClient ?? client()
        if !stateMachine.currCode.isEmpty || stateMachine.selectMode {
            // Keep an invisible non-empty markedText active so Qt/WeChat/Electron apps swallow raw keystrokes properly
            let preedit = "\u{200B}"
            activeClient?.setMarkedText(
                preedit,
                selectionRange: NSRange(location: preedit.utf16.count, length: 0),
                replacementRange: NSRange(location: NSNotFound, length: 0)
            )
            isComposing = true
        } else {
            clearMarkedTextIfNeeded(client: activeClient)
        }
    }

    func stateDidEmitOutput(_ action: TTOutputAction) {
        guard let activeClient = currentClient ?? client() else { return }
        isComposing = false
        activeClient.insertText(action.text, replacementRange: NSRange(location: NSNotFound, length: 0))
        if action.moveLeft {
            DispatchQueue.main.async {
                if let down = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_LeftArrow), keyDown: true),
                   let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_LeftArrow), keyDown: false) {
                    down.post(tap: .cghidEventTap)
                    up.post(tap: .cghidEventTap)
                }
            }
        }
    }

    // MARK: - TTPanelDelegate

    func panelDidPressNumber(_ num: Int) {
        stateMachine.keyDown(input: num)
        stateMachine.keyUp(input: num)
    }

    func panelDidPressCancel() {
        stateMachine.keyDown(input: TTStateMachine.cancelInput)
        stateMachine.keyUp(input: TTStateMachine.cancelInput)
    }

    func panelDidPressCommand(_ cmd: TTCommand) {
        if cmd == .relate && stateMachine.selectMode {
            stateMachine.commandInput(.prev)
        } else {
            stateMachine.commandInput(cmd)
        }
    }

    func panelDidCycleInputMode() {
        let all = TTInputMode.allCases
        let currIdx = all.firstIndex(of: TTSettings.shared.inputMode) ?? 0
        let next = all[(currIdx + 1) % all.count]
        applyInputMode(next)
    }

    func panelDidAdjustSize(delta: CGFloat) {
        let next = min(140, max(36, TTSettings.shared.boxSize + delta))
        applyBoxSize(next)
    }

    // MARK: - Menu Bar

    override func menu() -> NSMenu! {
        let menu = NSMenu(title: "三三輸入法")
        let settings = TTSettings.shared

        let pauseItem = NSMenuItem(
            title: settings.active ? "暫停輸入法 (單按 Shift)" : "恢復輸入法 (單按 Shift)",
            action: #selector(toggleActive(_:)),
            keyEquivalent: ""
        )
        menu.addItem(pauseItem)
        menu.addItem(.separator())

        // Top-level Input Mode items (IMK reliably dispatches top-level menu items)
        let laptopItem = NSMenuItem(title: TTInputMode.altKeys.displayName, action: #selector(selectModeLaptop(_:)), keyEquivalent: "")
        laptopItem.state = (settings.inputMode == .altKeys) ? .on : .off
        menu.addItem(laptopItem)

        let topRowItem = NSMenuItem(title: TTInputMode.topRowNumbers.displayName, action: #selector(selectModeTopRow(_:)), keyEquivalent: "")
        topRowItem.state = (settings.inputMode == .topRowNumbers) ? .on : .off
        menu.addItem(topRowItem)

        let numpadItem = NSMenuItem(title: TTInputMode.numpad.displayName, action: #selector(selectModeNumpad(_:)), keyEquivalent: "")
        numpadItem.state = (settings.inputMode == .numpad) ? .on : .off
        menu.addItem(numpadItem)

        menu.addItem(.separator())

        let sizeItem = NSMenuItem(title: "切換視窗大小 ([ / ]) — 目前 \(Int(settings.boxSize))px", action: #selector(cycleSizeFromMenu(_:)), keyEquivalent: "")
        menu.addItem(sizeItem)

        let capsMoveItem = NSMenuItem(title: "長按 Caps Lock 移至輸入位置右上方", action: #selector(toggleCapsLockMove(_:)), keyEquivalent: "")
        capsMoveItem.state = settings.capsLockMoveEnabled ? .on : .off
        menu.addItem(capsMoveItem)

        let scItem = NSMenuItem(title: "輸出簡體中文 (⌘⇧T)", action: #selector(toggleSC(_:)), keyEquivalent: "")
        scItem.state = settings.scOutput ? .on : .off
        menu.addItem(scItem)

        let lpItem = NSMenuItem(title: "長按功能 (0.4秒)", action: #selector(toggleLongPress(_:)), keyEquivalent: "")
        lpItem.state = settings.longPressEnabled ? .on : .off
        menu.addItem(lpItem)

        let freqItem = NSMenuItem(title: "常用字調前", action: #selector(toggleFreqSort(_:)), keyEquivalent: "")
        freqItem.state = settings.freqSortEnabled ? .on : .off
        menu.addItem(freqItem)

        let clearFreqItem = NSMenuItem(title: "清除常用字記錄", action: #selector(clearFreq(_:)), keyEquivalent: "")
        menu.addItem(clearFreqItem)

        menu.addItem(.separator())

        let openDirItem = NSMenuItem(title: "打開碼表資料夾 (dataset.db / default90.png)", action: #selector(openDataFolder(_:)), keyEquivalent: "")
        menu.addItem(openDirItem)

        let reloadItem = NSMenuItem(title: "重新載入碼表與圖片", action: #selector(reloadAssets(_:)), keyEquivalent: "")
        menu.addItem(reloadItem)

        return menu
    }

    private func cycleBoxSize() {
        let sizes: [CGFloat] = [36, 48, 60, 72, 96, 120]
        let curr = TTSettings.shared.boxSize
        let next = sizes.first(where: { $0 > curr + 1 }) ?? sizes[0]
        applyBoxSize(next)
    }

    private func applyBoxSize(_ sz: CGFloat) {
        TTSettings.shared.boxSize = sz
        TTSettings.shared.save()
        Self.sharedPanel.applySize(sz)
        Self.sharedPanel.render(state: stateMachine, sprites: Self.sharedSprites)
    }

    private func applyInputMode(_ mode: TTInputMode) {
        TTSettings.shared.inputMode = mode
        TTSettings.shared.save()
        Self.sharedPanel.render(state: stateMachine, sprites: Self.sharedSprites)
    }

    @objc func toggleActive(_ sender: Any?) {
        TTSettings.shared.active.toggle()
        stateMachine.resetToHome()
    }

    @objc func selectModeNumpad(_ sender: Any?) { applyInputMode(.numpad) }
    @objc func selectModeTopRow(_ sender: Any?) { applyInputMode(.topRowNumbers) }
    @objc func selectModeLaptop(_ sender: Any?) { applyInputMode(.altKeys) }
    @objc func cycleSizeFromMenu(_ sender: Any?) { cycleBoxSize() }
    @objc func toggleCapsLockMove(_ sender: Any?) {
        TTSettings.shared.capsLockMoveEnabled.toggle()
        if !TTSettings.shared.capsLockMoveEnabled {
            capsLockTimer?.invalidate()
            capsLockTimer = nil
        }
        TTSettings.shared.save()
    }

    private func movePanelNearCursor() {
        var anchorRect = NSRect.zero
        if let activeClient = currentClient ?? client() {
            let sel = activeClient.selectedRange()
            let queryRange = (sel.location != NSNotFound) ? NSRange(location: sel.location, length: 0) : NSRange(location: 0, length: 0)
            var actual = NSRange(location: 0, length: 0)
            anchorRect = activeClient.firstRect(forCharacterRange: queryRange, actualRange: &actual)
        }
        if anchorRect.origin == .zero && anchorRect.size == .zero {
            let mouse = NSEvent.mouseLocation
            anchorRect = NSRect(x: mouse.x, y: mouse.y, width: 1, height: 1)
        }
        Self.sharedPanel.moveToUpperRight(of: anchorRect, offsetX: 100, offsetY: 100)
    }

    @objc func toggleSC(_ sender: Any?) {
        TTSettings.shared.scOutput.toggle()
        TTSettings.shared.save()
        Self.sharedPanel.render(state: stateMachine, sprites: Self.sharedSprites)
    }

    @objc func toggleLongPress(_ sender: Any?) {
        TTSettings.shared.longPressEnabled.toggle()
        TTSettings.shared.save()
    }

    @objc func toggleFreqSort(_ sender: Any?) {
        TTSettings.shared.freqSortEnabled.toggle()
        TTSettings.shared.save()
    }

    @objc func clearFreq(_ sender: Any?) {
        Self.sharedFreq.clearAll()
    }

    @objc func openDataFolder(_ sender: Any?) {
        NSWorkspace.shared.open(TTSettings.appSupportDir)
    }

    @objc func reloadAssets(_ sender: Any?) {
        Self.sharedCore.reload()
        Self.sharedSprites.load()
        Self.sharedPanel.render(state: stateMachine, sprites: Self.sharedSprites)
    }
}
