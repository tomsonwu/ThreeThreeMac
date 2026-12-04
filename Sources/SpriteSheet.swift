import Cocoa

final class SpriteSheetLoader {
    // 10 rows x 9 cols: row 0 = home (0_1..0_9), rows 1..9 = subcodes (1_1..9_9)
    private(set) var grid: [[NSImage]] = []
    private(set) var compactGrid: [[NSImage]] = []
    private(set) var cornerIcons: [NSImage] = []
    private(set) var isLoaded: Bool = false

    init(path: String? = TTSettings.spriteSheetPath) {
        load(path: path)
    }

    func load(path: String? = TTSettings.spriteSheetPath) {
        grid = []
        compactGrid = []
        cornerIcons = []
        isLoaded = false

        guard let path = path,
              let nsImage = NSImage(contentsOfFile: path),
              let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return
        }

        let cols = 9
        let rows = 10
        let cellW = cgImage.width / cols
        let cellH = cgImage.height / rows
        guard cellW > 0, cellH > 0 else { return }

        // For rows 1..9 in compact mode (< 60px), crop out the bottom hint-character strip (y >= 70%)
        // and center each radical's actual ink bounding box inside a uniform 68% x 68% square canvas.
        let compactSide = min(Int(round(Double(cellW) * 0.68)), Int(round(Double(cellH) * 0.68)))
        let cutH = Int(round(Double(cellH) * 0.70))

        let imgW = cgImage.width
        let imgH = cgImage.height
        var rgba = [UInt8](repeating: 0, count: imgW * imgH * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        var hasPixels = false
        if let probeCtx = CGContext(
            data: &rgba,
            width: imgW,
            height: imgH,
            bitsPerComponent: 8,
            bytesPerRow: imgW * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) {
            probeCtx.draw(cgImage, in: CGRect(x: 0, y: 0, width: imgW, height: imgH))
            hasPixels = true
        }

        func isInk(_ x: Int, _ y: Int) -> Bool {
            let idx = (y * imgW + x) * 4
            let r = Int(rgba[idx]), g = Int(rgba[idx + 1]), b = Int(rgba[idx + 2]), a = Int(rgba[idx + 3])
            return a >= 25 && (r + g + b) < 700
        }

        for r in 0..<rows {
            var rowImages: [NSImage] = []
            var compactRowImages: [NSImage] = []
            for c in 0..<cols {
                let rect = CGRect(x: c * cellW, y: r * cellH, width: cellW, height: cellH)
                if let cropped = cgImage.cropping(to: rect) {
                    let img = NSImage(cgImage: cropped, size: NSSize(width: cellW, height: cellH))
                    rowImages.append(img)

                    if r >= 1, compactSide > 0, hasPixels {
                        var minX = cellW, maxX = -1, minY = cutH, maxY = -1
                        let baseX = c * cellW
                        let baseY = r * cellH
                        for dy in 0..<cutH {
                            for dx in 0..<cellW {
                                if isInk(baseX + dx, baseY + dy) {
                                    if dx < minX { minX = dx }
                                    if dx > maxX { maxX = dx }
                                    if dy < minY { minY = dy }
                                    if dy > maxY { maxY = dy }
                                }
                            }
                        }

                        if maxX >= minX, maxY >= minY {
                            let inkW = maxX - minX + 1
                            let inkH = maxY - minY + 1
                            let inkRect = CGRect(x: baseX + minX, y: baseY + minY, width: inkW, height: inkH)
                            if let inkCG = cgImage.cropping(to: inkRect),
                               let outCtx = CGContext(
                                   data: nil,
                                   width: compactSide,
                                   height: compactSide,
                                   bitsPerComponent: 8,
                                   bytesPerRow: 0,
                                   space: colorSpace,
                                   bitmapInfo: bitmapInfo
                               ) {
                                let maxFit = CGFloat(compactSide - 4)
                                let scale = min(1.0, maxFit / CGFloat(max(inkW, inkH)))
                                let drawW = CGFloat(inkW) * scale
                                let drawH = CGFloat(inkH) * scale
                                let drawX = (CGFloat(compactSide) - drawW) / 2.0
                                let drawY = (CGFloat(compactSide) - drawH) / 2.0
                                outCtx.interpolationQuality = .high
                                outCtx.draw(inkCG, in: CGRect(x: drawX, y: drawY, width: drawW, height: drawH))
                                if let centeredCG = outCtx.makeImage() {
                                    compactRowImages.append(NSImage(cgImage: centeredCG, size: NSSize(width: compactSide, height: compactSide)))
                                    continue
                                }
                            }
                        }
                        compactRowImages.append(img)
                    } else {
                        compactRowImages.append(img)
                    }
                }
            }
            grid.append(rowImages)
            compactGrid.append(compactRowImages)
        }

        // Build corner icons (originally 10_1..10_9) from Row 0 placed in bottom-right of a 1/0.5714 white canvas
        if grid.count > 0 && grid[0].count == 9 {
            let scale: CGFloat = 1.0 / 0.5714
            let canvasW = Int(round(CGFloat(cellW) * scale))
            let canvasH = Int(round(CGFloat(cellH) * scale))
            for c in 0..<9 {
                let src = grid[0][c]
                let cornerImg = NSImage(size: NSSize(width: canvasW, height: canvasH))
                cornerImg.lockFocus()
                NSColor.clear.set()
                NSRect(x: 0, y: 0, width: canvasW, height: canvasH).fill()
                // Bottom-right in AppKit (origin is bottom-left)
                let destRect = NSRect(x: canvasW - cellW, y: 0, width: cellW, height: cellH)
                src.draw(in: destRect, from: .zero, operation: .sourceOver, fraction: 1.0)
                cornerImg.unlockFocus()
                cornerIcons.append(cornerImg)
            }
        }

        isLoaded = (grid.count == 10 && grid[0].count == 9)
    }

    func icon(row: Int, col: Int, compact: Bool = false) -> NSImage? {
        let source = compact ? compactGrid : grid
        guard row >= 0, row < source.count, col >= 0, col < source[row].count else { return nil }
        return source[row][col]
    }

    func cornerIcon(index: Int) -> NSImage? {
        guard index >= 0, index < cornerIcons.count else { return nil }
        return cornerIcons[index]
    }
}
