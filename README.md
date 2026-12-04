# 三三正體中文輸入法 — macOS 原生版 (ThreeThreeMac)

將 [Hocti/ThreeThree](https://github.com/Hocti/ThreeThree)（基於已過期香港專利 `HK1035043` 製作的中文輸入法）移植至 macOS 原生 `InputMethodKit`（`IMKInputController`）架構的 Swift 實作。

於 macOS 右上角輸入法選單切換使用，日常打字無需開啟「輔助使用」或「輸入監控」權限。

> **免責與資源說明**：本專案**不包含**任何第三方字碼表或部首圖片素材。執行 `./build.sh` 只會自動產生空白資料庫結構與佔位格線圖供編譯與測試使用；請自行準備或製作 `dataset.db` 及 `default90.png` 並放入 `~/Library/Application Support/ThreeThree/`。

## 自行編譯與安裝

需要 macOS（Apple Silicon 或 Intel）與 Xcode Command Line Tools（`swiftc`）及 Python 3。

1. 編譯並執行單元測試：
   ```bash
   ./build.sh
   ```
   編譯完成後會輸出 `dist/ThreeThree.app` 與 `dist/ThreeThreeMac.zip`。

2. 安裝至 `~/Library/Input Methods/`：
   - **方法一（一鍵腳本）**：先切去 **ABC / 英文**，再執行 `chmod +x install_or_update.command` 並雙擊 `install_or_update.command`。
   - **方法二（手動）**：將 `dist/ThreeThree.app` 複製到 `~/Library/Input Methods/`。

3. **首次安裝完成後，請登出並重新登入 macOS**，再到 **系統設定 → 鍵盤 → 輸入方式 → 編輯 → 按 `+`**，於「繁體中文」分類下加入 **「三三輸入法」**。

4. 放入自訂碼表與筆劃圖：
   - 切至「三三輸入法」後，於右上角輸入法選單點選 **「打開碼表資料夾」**（即 `~/Library/Application Support/ThreeThree/`）。
   - 放入你的 `dataset.db`（SQLite 字碼表）及 `default90.png`（9 欄 × 10 行九宮格圖片），再於選單點選 **「重新載入碼表與圖片」** 即刻生效。

## 快捷鍵一覽

| 功能 | 快捷鍵 | 備註 |
| --- | --- | --- |
| **暫停 / 恢復（中英切換）** | **單按 `Shift`** | 暫停時視窗顯示磨砂玻璃遮罩；按住 `Shift + 字母` 照常輸入大寫英文 |
| **繁體 / 簡體切換** | **`⌘ + ⇧ + T`** | 簡體模式時視窗標題會顯示 `[簡]` |
| **縮小 / 放大九宮格** | **`[`** / **`]`** | 亦可點按視窗頂部 `−` / `+`（36px–140px；小於 60px 時自動隱藏底部提示小字並置中放大主字形） |
| **切換視窗四角位置** | **`⌘ + ⇧ + P`** | 亦可直接拖曳視窗頂部移動 |
| **移至輸入位置右上方** | **長按 `Caps Lock`** | 將視窗移到目前游標右上方約 100px（自動防超出螢幕；可於選單列開關） |
| **取消目前字碼 / 選字** | **`.`** 或 **`Esc`** | 首頁未打碼時按 `.` 為標點符號表 |

## 按鍵模式與九宮格操作

可點按視窗右上角模式按鈕（`筆電` / `0-9` / `Num`）或於狀態欄選單切換：

* **筆電右手九宮格模式（預設）**：
  * 數字九宮格：`7 8 9`（上排）、`u i o`（4 5 6）、`j k l`（1 2 3）
  * `0` 鍵：`m`（亦兼容主鍵盤 `0`）
  * `.` 鍵：`.` 或 `,`
  * 功能鍵：`;` / `=`（關聯字）、`p` / `-`（上頁／速選表）、`'`（同音字）、`/`（開關符號「」等）
* **主鍵盤數字鍵 (0–9) 模式**：支援主鍵盤 `0–9` 及外接 Numpad；打碼或選字期間按 `m` 亦對應 `0`。
* **Numpad 九宮格模式**：純外接數字鍵盤（`+` 關聯、`-` 上頁/速選、`*` 同音、`/` 開關符號）。

## 資料夾與設定檔說明

所有使用者資料存放於 `~/Library/Application Support/ThreeThree/`：

* `dataset.db`：字碼（`mapped_table`）、關聯字（`related_candidates_table`）、同音字（`word_meta`）及簡繁轉換（`ts_chinese_table`），結構與 [Hocti/ThreeThree](https://github.com/Hocti/ThreeThree) 相容。
* `default90.png`：9 欄 × 10 行九宮格圖片（第 1 行為基本筆劃，第 2–10 行為各子部件）。
* `user_freq.db`：獨立記錄個人常用字及連打詞頻，更換碼表不會遺失習慣（可於選單清除）。
* `tt_settings.ini`：視窗位置、大小、按鍵模式及各項功能開關設定。

## 致謝

本專案之資料表架構與輸入邏輯參考自 [Hocti/ThreeThree](https://github.com/Hocti/ThreeThree)。
