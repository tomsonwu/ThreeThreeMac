import Cocoa

protocol TTPanelDelegate: AnyObject {
    func panelDidPressNumber(_ num: Int)
    func panelDidPressCancel()
    func panelDidPressCommand(_ cmd: TTCommand)
    func panelDidCycleInputMode()
    func panelDidAdjustSize(delta: CGFloat)
}

final class TTGridButton: NSButton {
    var cornerImage: NSImage?
    var mainText: String = ""
    var slotLabel: String = ""
    var imageAlpha: CGFloat = 1.0
    var compactBleed: Bool = false

    override var mouseDownCanMoveWindow: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let bgColor: NSColor = isHighlighted
            ? NSColor.controlAccentColor.withAlphaComponent(0.25)
            : NSColor.controlBackgroundColor
        bgColor.setFill()
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6)
        path.fill()

        NSColor.separatorColor.setStroke()
        path.lineWidth = 1
        path.stroke()

        if let img = image, mainText.isEmpty {
            let cellMin = min(bounds.width, bounds.height)
            let isCompact = cellMin <= 60
            NSGraphicsContext.saveGraphicsState()
            path.addClip()
            let insetRect: NSRect
            if isCompact && compactBleed {
                insetRect = NSRect(x: -2.0, y: -1.0, width: bounds.width + 4.0, height: bounds.height + 2.5)
            } else {
                insetRect = bounds.insetBy(dx: 1.0, dy: 1.0)
            }
            img.draw(in: insetRect, from: .zero, operation: .sourceOver, fraction: imageAlpha, respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
        } else if !mainText.isEmpty {
            let cellMin = min(bounds.width, bounds.height)
            let isCompact = cellMin <= 60
            if let corner = cornerImage, !isCompact {
                let cSize = cellMin * 0.40
                let cRect = NSRect(x: bounds.width - cSize - 3, y: bounds.height - cSize - 3, width: cSize, height: cSize)
                corner.draw(in: cRect, from: .zero, operation: .sourceOver, fraction: 0.40, respectFlipped: true, hints: nil)
            }

            let ratio: CGFloat
            if mainText.count == 1 {
                ratio = isCompact ? 0.58 : 0.54
            } else if bounds.width > bounds.height * 1.4 {
                ratio = isCompact ? 0.44 : 0.44
            } else {
                ratio = isCompact ? 0.36 : 0.38
            }
            let fontSize = max(11, cellMin * ratio)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: fontSize, weight: .medium),
                .foregroundColor: NSColor.labelColor
            ]
            let attrStr = NSAttributedString(string: mainText, attributes: attrs)
            let strSize = attrStr.size()
            let textRect = NSRect(
                x: (bounds.width - strSize.width) / 2,
                y: (bounds.height - strSize.height) / 2,
                width: strSize.width,
                height: strSize.height
            )
            attrStr.draw(in: textRect)
        }

        if !slotLabel.isEmpty {
            let isCompact = min(bounds.width, bounds.height) <= 60
            let sAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: isCompact ? 8 : 9, weight: .regular),
                .foregroundColor: NSColor.secondaryLabelColor.withAlphaComponent(isCompact ? 0.75 : 1.0)
            ]
            let sStr = NSAttributedString(string: slotLabel, attributes: sAttrs)
            sStr.draw(at: NSPoint(x: isCompact ? 3 : 5, y: isCompact ? 1 : 3))
        }
    }
}

final class TTHeaderModeButton: NSButton {
    override var mouseDownCanMoveWindow: Bool { false }
}

final class TTPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    weak var gridDelegate: TTPanelDelegate?

    private let headerLabel = NSTextField(labelWithString: "三三")
    private let shrinkButton = TTHeaderModeButton()
    private let growButton = TTHeaderModeButton()
    private let modeButton = TTHeaderModeButton()
    private var numButtons: [Int: TTGridButton] = [:]
    private var zeroBtn = TTGridButton()
    private var cancelBtn = TTGridButton()
    private let containerView = NSView()
    private let pauseOverlay = NSVisualEffectView()
    private let pauseLabel = NSTextField(wrappingLabelWithString: "已暫停\n按 Shift 恢復")

    init() {
        super.init(
            contentRect: NSRect(x: 100, y: 100, width: 240, height: 320),
            styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.popUpMenuWindow)))
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        hidesOnDeactivate = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true

        setupUI()
        applySize(TTSettings.shared.boxSize)
        restorePosition()
    }

    private func setupUI() {
        let visual = NSVisualEffectView(frame: .zero)
        visual.material = .hudWindow
        visual.state = .active
        visual.blendingMode = .behindWindow
        contentView = visual

        headerLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        headerLabel.textColor = .labelColor
        headerLabel.alignment = .left
        visual.addSubview(headerLabel)

        shrinkButton.bezelStyle = .rounded
        shrinkButton.controlSize = .mini
        shrinkButton.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        shrinkButton.title = "−"
        shrinkButton.target = self
        shrinkButton.action = #selector(shrinkClicked)
        visual.addSubview(shrinkButton)

        growButton.bezelStyle = .rounded
        growButton.controlSize = .mini
        growButton.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        growButton.title = "+"
        growButton.target = self
        growButton.action = #selector(growClicked)
        visual.addSubview(growButton)

        modeButton.bezelStyle = .rounded
        modeButton.controlSize = .mini
        modeButton.font = NSFont.systemFont(ofSize: 10, weight: .medium)
        modeButton.title = "筆電"
        modeButton.target = self
        modeButton.action = #selector(modeClicked)
        visual.addSubview(modeButton)

        visual.addSubview(containerView)

        pauseOverlay.material = .hudWindow
        pauseOverlay.state = .active
        pauseOverlay.blendingMode = .withinWindow
        pauseOverlay.wantsLayer = true
        pauseOverlay.layer?.cornerRadius = 8
        pauseOverlay.layer?.masksToBounds = true
        pauseOverlay.layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.35).cgColor
        pauseOverlay.isHidden = true

        pauseLabel.alignment = .center
        pauseLabel.textColor = .secondaryLabelColor
        pauseLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        pauseLabel.isBezeled = false
        pauseLabel.drawsBackground = false
        pauseLabel.isEditable = false
        pauseLabel.isSelectable = false
        pauseOverlay.addSubview(pauseLabel)
        visual.addSubview(pauseOverlay)

        for n in 1...9 {
            let btn = TTGridButton()
            btn.tag = n
            btn.slotLabel = "\(n)"
            btn.target = self
            btn.action = #selector(numberClicked(_:))
            containerView.addSubview(btn)
            numButtons[n] = btn
        }

        zeroBtn.mainText = "標點"
        zeroBtn.slotLabel = "0"
        zeroBtn.target = self
        zeroBtn.action = #selector(zeroClicked)
        containerView.addSubview(zeroBtn)

        cancelBtn.mainText = "取消"
        cancelBtn.slotLabel = "."
        cancelBtn.target = self
        cancelBtn.action = #selector(cancelClicked)
        containerView.addSubview(cancelBtn)

    }

    func applySize(_ boxSize: CGFloat) {
        let isUltraCompact = boxSize <= 42
        let isCompact = boxSize <= 60
        let gap: CGFloat = isUltraCompact ? 2 : (isCompact ? 3 : 4)
        let pad: CGFloat = isUltraCompact ? 4 : (isCompact ? 5 : 8)
        let headerH: CGFloat = isUltraCompact ? 22 : (isCompact ? 24 : 26)
        let gridW = boxSize * 3 + gap * 2
        let gridH = boxSize * 4 + gap * 3
        let totalW = gridW + pad * 2
        let totalH = gridH + pad * 2 + headerH

        setContentSize(NSSize(width: totalW, height: totalH))
        let modeBtnW: CGFloat = isUltraCompact ? 32 : (isCompact ? 38 : 48)
        let sizeBtnW: CGFloat = isUltraCompact ? 18 : (isCompact ? 20 : 22)
        let btnGap: CGFloat = isCompact ? 2 : 3
        let rightControlsW = modeBtnW + sizeBtnW * 2 + btnGap * 2
        let headerY = totalH - headerH + 1
        headerLabel.font = NSFont.systemFont(ofSize: isUltraCompact ? 10 : 12, weight: .semibold)
        modeButton.font = NSFont.systemFont(ofSize: isUltraCompact ? 9 : 10, weight: .medium)
        headerLabel.frame = NSRect(x: pad + 2, y: totalH - headerH, width: max(30, gridW - rightControlsW - 4), height: 20)
        let modeX = pad + gridW - modeBtnW
        let growX = modeX - btnGap - sizeBtnW
        let shrinkX = growX - btnGap - sizeBtnW
        shrinkButton.frame = NSRect(x: shrinkX, y: headerY, width: sizeBtnW, height: 19)
        growButton.frame = NSRect(x: growX, y: headerY, width: sizeBtnW, height: 19)
        modeButton.frame = NSRect(x: modeX, y: headerY, width: modeBtnW, height: 19)
        containerView.frame = NSRect(x: pad, y: pad, width: gridW, height: gridH)
        pauseOverlay.frame = NSRect(x: pad, y: pad, width: gridW, height: gridH)
        let pFontSize: CGFloat = isCompact ? 11 : 14
        pauseLabel.font = NSFont.systemFont(ofSize: pFontSize, weight: .semibold)
        let labelH: CGFloat = isCompact ? 34 : 44
        pauseLabel.frame = NSRect(x: 6, y: (gridH - labelH) / 2, width: gridW - 12, height: labelH)

        let layout: [[Int]] = [
            [7, 8, 9],
            [4, 5, 6],
            [1, 2, 3]
        ]
        for (rowIdx, rowNums) in layout.enumerated() {
            let y = CGFloat(3 - rowIdx) * (boxSize + gap)
            for (colIdx, num) in rowNums.enumerated() {
                let x = CGFloat(colIdx) * (boxSize + gap)
                numButtons[num]?.frame = NSRect(x: x, y: y, width: boxSize, height: boxSize)
            }
        }
        zeroBtn.frame = NSRect(x: 0, y: 0, width: boxSize * 2 + gap, height: boxSize)
        cancelBtn.frame = NSRect(x: (boxSize + gap) * 2, y: 0, width: boxSize, height: boxSize)
    }

    func restorePosition() {
        let settings = TTSettings.shared
        if settings.windowX >= 0 && settings.windowY >= 0 {
            setFrameOrigin(NSPoint(x: settings.windowX, y: settings.windowY))
        } else if let screen = NSScreen.main?.visibleFrame {
            let x = screen.maxX - frame.width - 24
            let y = screen.minY + 48
            setFrameOrigin(NSPoint(x: x, y: y))
        }
    }

    func cyclePosition() {
        guard let screen = NSScreen.main?.visibleFrame else { return }
        let margin: CGFloat = 24
        let positions = [
            NSPoint(x: screen.maxX - frame.width - margin, y: screen.minY + margin),
            NSPoint(x: screen.minX + margin, y: screen.minY + margin),
            NSPoint(x: screen.maxX - frame.width - margin, y: screen.maxY - frame.height - margin),
            NSPoint(x: screen.minX + margin, y: screen.maxY - frame.height - margin)
        ]
        let curr = frame.origin
        var bestIdx = 0
        var bestDist = CGFloat.greatestFiniteMagnitude
        for (i, p) in positions.enumerated() {
            let d = hypot(curr.x - p.x, curr.y - p.y)
            if d < bestDist {
                bestDist = d
                bestIdx = i
            }
        }
        let next = positions[(bestIdx + 1) % positions.count]
        setFrameOrigin(next)
        TTSettings.shared.windowX = next.x
        TTSettings.shared.windowY = next.y
        TTSettings.shared.save()
    }

    func moveToUpperRight(of anchorRect: NSRect, offsetX: CGFloat = 100, offsetY: CGFloat = 100) {
        let anchorPoint = NSPoint(x: anchorRect.maxX, y: anchorRect.maxY)
        let screen = NSScreen.screens.first(where: { $0.frame.contains(anchorPoint) }) ?? NSScreen.main
        var targetX = anchorPoint.x + offsetX
        var targetY = anchorPoint.y + offsetY

        if let visible = screen?.visibleFrame {
            let margin: CGFloat = 12
            let minX = visible.minX + margin
            let maxX = max(minX, visible.maxX - frame.width - margin)
            let minY = visible.minY + margin
            let maxY = max(minY, visible.maxY - frame.height - margin)
            targetX = min(max(targetX, minX), maxX)
            targetY = min(max(targetY, minY), maxY)
        }

        let targetOrigin = NSPoint(x: round(targetX), y: round(targetY))
        setFrameOrigin(targetOrigin)
        TTSettings.shared.windowX = targetOrigin.x
        TTSettings.shared.windowY = targetOrigin.y
        TTSettings.shared.save()
    }

    func render(state: TTStateMachine, sprites: SpriteSheetLoader) {
        headerLabel.stringValue = state.statusTitle
        let mode = TTSettings.shared.inputMode
        switch mode {
        case .altKeys: modeButton.title = "筆電"
        case .topRowNumbers: modeButton.title = "0-9"
        case .numpad: modeButton.title = "Num"
        }

        let isLaptop = (mode == .altKeys)
        let isCompact = TTSettings.shared.boxSize <= 60
        let laptopLabels: [Int: String] = isCompact
            ? [7: "7", 8: "8", 9: "9", 4: "U", 5: "I", 6: "O", 1: "J", 2: "K", 3: "L"]
            : [7: "7", 8: "8", 9: "9", 4: "4 U", 5: "5 I", 6: "6 O", 1: "1 J", 2: "2 K", 3: "3 L"]
        for n in 1...9 {
            numButtons[n]?.slotLabel = isLaptop ? (laptopLabels[n] ?? "\(n)") : "\(n)"
        }
        zeroBtn.slotLabel = isLaptop ? (isCompact ? "M" : "0 M") : "0"

        for n in 1...9 {
            guard let btn = numButtons[n] else { continue }
            switch state.buttonContent(forNumber: n) {
            case .homeIcon(let idx):
                btn.mainText = sprites.isLoaded ? "" : "碼\(n)"
                btn.image = sprites.icon(row: 0, col: idx)
                btn.imageAlpha = (state.currCode.count >= 2) ? 0.42 : 1.0
                btn.compactBleed = true
                btn.cornerImage = nil
            case .subIcon(let row, let col):
                let hideSubHints = TTSettings.shared.boxSize < 60
                btn.mainText = sprites.isLoaded ? "" : "\(row)-\(n)"
                btn.image = sprites.icon(row: row, col: col, compact: hideSubHints)
                btn.imageAlpha = 1.0
                btn.compactBleed = false
                btn.cornerImage = nil
            case .candidate(let text, let cornerIdx):
                btn.image = nil
                btn.mainText = text
                btn.cornerImage = sprites.cornerIcon(index: cornerIdx)
            case .empty:
                btn.image = nil
                btn.mainText = ""
                btn.cornerImage = nil
            }
            btn.needsDisplay = true
        }

        if state.selectMode {
            zeroBtn.mainText = "下頁"
        } else if state.currCode.count >= 2 {
            zeroBtn.mainText = "確定"
        } else if state.currCode.count == 1 {
            zeroBtn.mainText = "姓氏"
        } else {
            zeroBtn.mainText = "選字"
        }
        zeroBtn.needsDisplay = true
        cancelBtn.mainText = state.selectMode || !state.currCode.isEmpty ? "取消" : "標點"
        cancelBtn.needsDisplay = true

        let isPaused = !TTSettings.shared.active
        pauseOverlay.isHidden = !isPaused
        containerView.alphaValue = isPaused ? 0.25 : 1.0
    }

    @objc private func modeClicked() {
        gridDelegate?.panelDidCycleInputMode()
    }

    @objc private func shrinkClicked() {
        gridDelegate?.panelDidAdjustSize(delta: -12)
    }

    @objc private func growClicked() {
        gridDelegate?.panelDidAdjustSize(delta: 12)
    }

    @objc private func numberClicked(_ sender: NSButton) {
        gridDelegate?.panelDidPressNumber(sender.tag)
    }

    @objc private func zeroClicked() {
        gridDelegate?.panelDidPressNumber(0)
    }

    @objc private func cancelClicked() {
        gridDelegate?.panelDidPressCancel()
    }

    @objc private func relateClicked() {
        gridDelegate?.panelDidPressCommand(.relate)
    }
}
