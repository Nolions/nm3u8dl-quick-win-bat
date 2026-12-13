# Proposal

## Why

目前每次使用 `N_m3u8DL-RE` 下載 m3u8 串流時，都需要手動組裝包含串流網址、`--save-dir`、`--save-name`、`--header` 與 `--del-after-done` 的長指令，既繁瑣又容易打錯參數或跳脫字元。建立一個 Windows `.bat` 包裝工具，將常用選項設為預設值並允許透過參數覆寫，可大幅簡化日常下載流程。

## What Changes

- 新增 Windows 批次腳本工具（`nm3u8dl.bat`），封裝並執行 `N_m3u8DL-RE "<url>" --save-dir "<save_dir>" --save-name "<save_name>" --header "Referer: <referer>" --del-after-done`。
- 支援以位置參數帶入所有雙引號欄位：
  - 第 1 參數（必填）：m3u8 串流網址
  - 第 2 參數（必填）：輸出檔名（`--save-name`）
  - 第 3 參數（選填，預設 `D:\`）：儲存目錄（`--save-dir`）
  - 第 4 參數（選填，預設 `https://fc2stream.tv/`）：Referer 網址，由腳本自動組裝為 `--header "Referer: <referer>"`
- 支援雙擊或無參數執行時進入互動輸入模式，依序提示輸入必填的網址與檔名，以及選填的儲存目錄與 Referer（按 Enter 沿用預設值）。
- 提供基本防呆與使用說明：支援說明旗標（`/?`、`-h`、`--help`）、檢查必填參數與 `N_m3u8DL-RE` 執行檔是否存在，並妥善處理 Windows 命令列尾端反斜線（如 `D:\`）與特殊字元跳脫問題。
- 新增 `README.md` 說明工具用法、參數順序、預設值與範例。

## Capabilities

### New Capabilities
- `m3u8-download-wrapper`: Windows `.bat` 命令列與互動式包裝介面，負責參數解析、預設值套用、Referer Header 組裝、參數安全跳脫與呼叫 `N_m3u8DL-RE` 執行下載。

### Modified Capabilities
<!-- 無既有規格變更 -->

## Impact

- 新增專案根目錄檔案：`nm3u8dl.bat`、`README.md`（以及自動化驗證腳本或測試說明，視實作階段安排）。
- 外部依賴：執行環境需安裝 `N_m3u8DL-RE`（位於系統 `PATH` 或與 `.bat` 同目錄）。
- 無既有程式碼或 API 破壞性變更。
