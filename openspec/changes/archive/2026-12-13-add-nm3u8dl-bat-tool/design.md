# Design

## Context

本專案為全新的 Windows 批次工具（`nm3u8dl.bat`），用於封裝 `N_m3u8DL-RE` 的常用下載指令。動機詳見 [proposal.md](proposal.md)，外部行為與驗收情境詳見 [specs/m3u8-download-wrapper/spec.md](specs/m3u8-download-wrapper/spec.md)。

目標環境為 Windows（`cmd.exe`），已確認環境中的 `N_m3u8DL-RE.exe`（v0.3.0.0）為 .NET 應用程式，採用標準 Windows `CommandLineToArgvW` 規則解析命令列引數。

## Goals / Non-Goals

**Goals:**
- 以純 Windows `.bat` 腳本實作，除 `N_m3u8DL-RE` 外不依賴額外執行環境（不需 Python、Node.js 或 PowerShell）。
- 正確處理 Windows 命令列引數跳脫，特別是預設路徑 `D:\` 尾端反斜線與含空白/特殊字元（`&`、`?`、`=`、`!`）的網址與檔名。
- 同時兼顧 CLI 自動化呼叫（不暫停、正確回傳 exit code）與直接雙擊互動操作（提示輸入、執行結束後 `pause`）。
- 讓實作能以不發送實際網路請求的方式，完整驗證 .NET 命令列引數解析結果。

**Non-Goals:**
- 不封裝 `N_m3u8DL-RE` 的其他進階選項（例如 `--thread-count`、`--key`、字幕/音軌選擇或批次清單檔）。
- 不支援 macOS / Linux shell。
- 不實作內建下載器或自動下載安裝 `N_m3u8DL-RE`。

## Decisions

### 1. 尾端反斜線跳脫（`D:\` 與 `CommandLineToArgvW` 陷阱）
- **決策**：在將 `SAVE_DIR` 傳給 `--save-dir "<SAVE_DIR>"` 之前，若路徑尾端帶有反斜線（`\`），計算連續尾端反斜線數量並將其加倍（例如 `D:\` → `D:\\`，`D:\My Videos\` → `D:\My Videos\\`）。
- **理由**：`N_m3u8DL-RE` 遵循 Windows `CommandLineToArgvW` / Microsoft C++ 引數解析規則，雙引號前的 `\"` 會被解析為字面雙引號 `"` 而非結束引號，導致 `--save-dir "D:\"` 吞掉後方的 `--save-name` 與 `--header`。將尾端反斜線加倍後，`\\"` 會被正確解碼為單一反斜線加上引號結尾，使程式收到精確的 `D:\`。
- **考慮的替代方案**：移除尾端反斜線。對於一般子目錄可行，但對磁碟根目錄 `D:\` 移除反斜線會變成 `D:`（在 Windows 中代表 D 槽的「目前工作目錄」而非根目錄），因此不採用。

### 2. `DisableDelayedExpansion` 與安全變數操作
- **決策**：腳本全程以 `setlocal EnableExtensions DisableDelayedExpansion` 執行，所有賦值一律採用雙引號形式 `set "VAR=value"`；僅在處理尾端反斜線的獨立小工具副程式中操作 `SAVE_DIR`，避免將使用者輸入的 `URL` 或 `SAVE_NAME` 暴露在 `EnableDelayedExpansion` 下。互動模式以 `set /p` 讀取後，透過 `set "VAR=%VAR:"=%"` 去除使用者可能誤貼入的外層雙引號（例如拖曳資料夾進視窗時系統自動補上的引號）。
- **理由**：若全域開啟 `EnableDelayedExpansion`，網址或檔名中的 `!` 會被吃掉；若未加引號賦值，網址中的 `&` 或 `=` 會被 `cmd.exe` 當成指令分隔符或語法錯誤。
- **考慮的替代方案**：呼叫副程式使用 `%~1` 去除引號。但 `call` 會再次展開 `%` 並容易受特殊字元影響，直接在無引號風險的 `set "VAR=%VAR:"=%"` 處理更安全（Windows 路徑、檔名與合法 URL 本身不含字面雙引號）。

### 3. CLI 與互動模式分流及結束行為
- **決策**：
  - 若 `%~1` 為 `/?`、`-h` 或 `--help`（不分大小寫）：顯示使用說明與預設值後立即 `exit /b 0`（不暫停）。
  - 若 `%~1` 與 `%~2`（以及 `%~3`、`%~4`）皆為空：判定為無參數呼叫，設定 `INTERACTIVE=1` 進入互動輸入模式；依序提示輸入必填的 URL 與檔名、選填的儲存目錄（顯示預設 `D:\`）與 Referer 網址（顯示預設 `https://fc2stream.tv/`）。互動模式無論成功、缺漏必填值或找不到執行檔，結束前皆執行 `pause`，再以對應 exit code 退出。
  - 若為 CLI 模式但缺少必填參數（例如僅提供第 1 參數、或第 1 參數為 `""` 但提供第 2 參數）：印出錯誤訊息與使用說明，不暫停，直接 `exit /b 1`。
  - CLI 模式中若第 3 參數為 `""` 但有提供第 4 參數：將第 3 參數視為空並回退預設值 `D:\`，同時套用第 4 參數。
- **理由**：讓雙擊執行者有清楚的互動引導且視窗不會一閃即逝，同時維持 CLI 與其他腳本串接時的非阻塞特性。

### 4. `N_m3u8DL-RE` 執行檔解析與驗證策略
- **決策**：
  - 依序查找執行檔：先檢查腳本同目錄 `%~dp0N_m3u8DL-RE.exe`，若不存在則以 `where N_m3u8DL-RE >nul 2>&1` 確認系統 `PATH` 是否可用並以 `N_m3u8DL-RE` 呼叫；兩者皆無時輸出錯誤訊息並回傳非零 exit code。
  - 呼叫完畢立即將 `%ERRORLEVEL%` 存入變數 `EXIT_CODE`（避免後續 `if` 或 `pause` 覆蓋），最後以 `exit /b %EXIT_CODE%` 回傳。
  - 自動化測試時，透過在測試暫存目錄編譯極簡的 C#/.NET 假 `N_m3u8DL-RE.exe`（印出每個 `args[i]` 並支援回傳指定 exit code）並置於 `PATH` 最前方，即可在無需連網下真實測試 `CommandLineToArgvW` 與所有規格情境。
- **考慮的替代方案**：新增環境變數覆寫執行檔路徑。雖然方便，但會引入規格外介面；利用標準 `PATH` 優先順序加上真實 .NET 假執行檔即可零額外介面完成高擬真驗證。

### 5. 編碼與換行格式
- **決策**：`nm3u8dl.bat` 以 **UTF-8（無 BOM）** 與 **CRLF（`\r\n`）** 儲存，並在腳本開頭執行 `chcp 65001 >nul` 以支援含中文或 Unicode 字元的檔名與路徑。
- **理由**：`cmd.exe` 解析帶 UTF-8 BOM 的 `.bat` 會導致第一行報錯，且 LF 換行在某些標籤跳轉（`goto`）情境下容易發生偏移錯誤。

## Risks / Trade-offs

- **[未加引號的 CLI 網址含 `&` 字元]** → 若使用者在命令列執行 `nm3u8dl.bat https://a.com/x?a=1&b=2 name` 而未替網址加上雙引號，`cmd.exe` 會在進入腳本前就將 `&` 視為指令分隔符。緩解方式：在 `--help` 使用說明與 `README.md` 明確強調網址應以雙引號包覆，互動模式則透過 `set /p` 不受此限制。
- **[`chcp 65001` 改變呼叫端主控台字碼頁]** → 若使用者在既有 `cmd` 視窗執行 CLI 模式，字碼頁會切換為 UTF-8（65001）。緩解方式：對現代 Windows Terminal / PowerShell / cmd 影響極低且有助正確顯示 Unicode 輸出；可於必要時記錄並在結束前還原原字碼頁，或維持簡潔實作。
- **[硬編碼 `--del-after-done` 旗標]** → 目前固定傳遞 `--del-after-done`，符合需求；若未來需要選擇保留暫存檔，可在不破壞既有 4 個位置參數的前提下擴充。
