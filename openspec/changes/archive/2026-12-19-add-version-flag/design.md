# Design

## Context

`nm3u8dl.bat` 目前已採用單一純批次檔架構（UTF-8 無 BOM、CRLF 換行、`EnableDelayedExpansion`），在 `:parse_loop` 解析命令列旗標，並於下載階段依序從 `!SCRIPT_DIR!` 與系統 `PATH` 尋找 `N_m3u8DL-RE.exe`。本設計針對 `proposal.md` 所定義的 `-v` / `--version` 旗標，說明如何在 Windows `cmd.exe` 限制下安全擷取與顯示 `N_m3u8DL-RE` 與 `ffmpeg` 兩者的版本資訊（需求詳見 `specs/m3u8-download-wrapper/spec.md`）。

## Goals / Non-Goals

**Goals:**
- 以零外部依賴（純 Windows CMD 語法）支援 `-v` / `--version`，並確保 UTF-8 輸出不亂碼。
- 在腳本同目錄含空白字元、或執行檔來自 `PATH` 的各種情況下，皆能正確呼叫 `N_m3u8DL-RE --version` 與 `ffmpeg -version` 並擷取第一行非空白輸出。
- 處理 `ffmpeg -version` 輸出含括號（如 `Copyright (c)`）與多行編譯資訊的批次檔解析陷阱，避免語法錯誤或洗版。
- 維持自動化測試完全離線、可於 `tests/test_nm3u8dl.ps1` 以暫時編譯的 mock 執行檔覆蓋所有路徑與缺失狀態。

**Non-Goals:**
- 不為 `nm3u8dl.bat` 本身維護或輸出手動版本號（腳本非編譯發行產物，僅回報外部依賴工具版本）。
- 不修改現有下載指令參數（不新增 `-M format=mp4` 或 `--ffmpeg-binary-path`），也不在下載模式下強制檢查 `ffmpeg.exe`。
- 不嘗試以正則解析或改寫 `N_m3u8DL-RE` / `ffmpeg` 的版本字串格式，僅保留其第一行原始版本輸出，避免因上游版本格式異動導致解析失效。

## Decisions

### 1. 不維護 `nm3u8dl.bat` 自身版本號
- **決定**：`-v` / `--version` 僅輸出外部依賴工具 `N_m3u8DL-RE` 與 `ffmpeg` 的版本資訊，不在腳本內硬編碼 `SCRIPT_VERSION`。
- **替代方案**：在 `.bat` 內維護常數（例如 `1.0.0`）或由 `git describe` 讀取 → 否決，`.bat` 屬於未編譯的輕量包裝腳本，手動遞增版本號缺乏實務意義，且複製到 `PATH` 目錄後亦無 `.git` 可讀取。

### 2. 旗標解析與提前退出行為
- **決定**：在 `:parse_loop` 中比照 `/?` / `-h` / `--help`，新增不分大小寫的 `-v` 與 `--version` 分支，命中後直接跳轉至 `:show_version`，印出兩行外部工具版本資訊並 `exit /b 0`。
- **輸出格式**：
  ```text
  N_m3u8DL-RE: <版本第一行 | 未找到 | 無法取得版本>
  ffmpeg: <版本第一行 | 未找到 | 無法取得版本>
  ```
- **理由**：與 `--help` 行為一致，不進入互動提示、不暫停，且當其中一項外部工具缺失時仍以 `0` 退出，方便使用者把 `nm3u8dl -v` 當作快速環境診斷指令。

### 3. 共用執行檔尋找與子程序擷取策略
- **決定**：
  1. 抽取（或統一）執行檔解析邏輯，依「`!SCRIPT_DIR!<exe>.exe` 優先，其次 `where <name> >nul 2>&1`」分別解析 `N_m3u8DL-RE` 與 `ffmpeg`，避免下載與版本查詢出現不同的尋找優先順序。
  2. 以共用子程序 `:read_first_line "<exe>" "<arg>" <out_var>` 執行版本查詢：
     ```bat
     :read_first_line
     set "%~3="
     for /f "delims=" %%L in ('""%~1" %~2 2^>nul"') do (
         if not defined %~3 set "%~3=%%L"
     )
     exit /b 0
     ```
  3. 狀態判定規則：
     - 執行檔不存在 → 顯示 `未找到`。
     - 執行檔存在但 `<out_var>` 為空（例如執行失敗或無 stdout 輸出）→ 顯示 `無法取得版本`。
     - 否則直接以延遲展開 `echo <Tool>: !<out_var>!` 輸出。
- **為何使用 `'""%~1" %~2 2^>nul"'` 外層雙引號包裹**：
  - `for /f` 內部透過 `cmd /c` 執行指令；當 `%~1` 含空白且帶引號（如 `"C:\My Tools\ffmpeg.exe"`）時，若未在最外層再包一對雙引號，`cmd /c` 會剝除路徑本身的引號導致執行失敗。加上外層雙引號後，`cmd /c` 只剝除最外層引號，保留 `"%~1"` 完整路徑。
- **為何保留 `if not defined %~3 set "%~3=%%L"` 並以雙引號包住賦值**：
  - `ffmpeg -version` 會輸出數十行且第一行包含 `Copyright (c) ...` 的括號；在 `set "%~3=%%L"` 加引號與輸出時使用 `!VAR!` 可安全避開括號與 `&`/`|` 等特殊字元造成的批次檔語法崩潰，同時只保留第一行非空白內容。
- **替代方案**：使用暫存檔重定向 stdout 再 `set /p` 讀取第一行 → 否決，需額外處理 `%TEMP%` 檔名衝突、清理與權限問題，不如 `for /f` 乾淨無副作用。

### 4. 測試架構擴充（`tests/test_nm3u8dl.ps1`）
- **決定**：
  - 擴充既有的暫時 .NET mock `N_m3u8DL-RE.exe`：當第一個參數為 `--version` 時，輸出可控的版本字串（透過環境變數 `MOCK_NM3U8DL_VERSION` 覆寫，預設輸出模擬版本如 `0.3.0-beta+mock`，或設定為空以模擬無輸出），不印出 `MOCK_INVOKED=1`（或另外區分下載呼叫與版本查詢），確保現有下載測試完全不受影響。
  - 在同一個 `$tempDir` 編譯第二支暫時 .NET mock `ffmpeg.exe`：當參數為 `-version` 時，輸出多行模擬 `ffmpeg` 版本資訊（首行含 `Copyright (c)`，後續含 `built with ...` 與 `configuration: ...`），並支援透過環境變數 `MOCK_FFMPEG_VERSION` 模擬空輸出。
  - 測試案例透過 `-PathOverride`（僅保留 `System32` 或單獨放入某一個 mock 的子目錄）與含空白的目錄名稱，離線驗證所有情境與 `--help` 更新。

## Risks / Trade-offs

- **[Risk] 部分工具將版本輸出到 `stderr` 或在 `PATH` 上遇到 `.bat`/`.cmd` 包裝腳本** → 目前 `N_m3u8DL-RE --version` 與 `ffmpeg -version` 皆輸出至 `stdout`；透過 `2^>nul` 抑制無關錯誤訊息可避免雜訊汙染版本行。若未來某工具改輸出至 `stderr`，可在測試或後續小版本調整為 `2^>^&1` 並搭配 exit code 過濾。
- **[Risk] 版本字串若包含驚嘆號 `!` 在 `EnableDelayedExpansion` 下會被吃掉** → 標準語意化版本與 `ffmpeg -version` 首行不含 `!`；若未來有需求，可在 `:read_first_line` 中暫時切回 `DisableDelayedExpansion` 處理。
- **[Risk] 既有下載測試中 `tests/test_nm3u8dl.ps1` 以 `$res.Invoked`（`MOCK_INVOKED=1`）驗證未觸發下載** → mock `N_m3u8DL-RE.exe` 在收到 `--version` 時直接輸出版本並返回，不印出 `MOCK_INVOKED=1`，使既有與新增測試對「是否觸發下載」的語意保持清晰一致。
