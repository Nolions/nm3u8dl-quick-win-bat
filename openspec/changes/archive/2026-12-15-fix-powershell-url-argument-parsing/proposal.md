# Proposal

## Why

在 Windows PowerShell（包含 Windows PowerShell 5.1 與 PowerShell 7 預設模式）直接執行 `nm3u8dl "<url>" "<save-name>"` 時，若串流網址包含 `,`、`=`、`;` 或 `&`（例如 `https://.../tp2nc6b6szfd_,n,.urlset/master.m3u8?t=...&s=...&node=...`），PowerShell 在呼叫 `nm3u8dl.bat` 前會移除無空白參數的外層雙引號，導致 `cmd.exe` 於進入 `.bat` 之前即以 `&` 切斷整行指令（甚至將 `&node=...` 當作獨立命令執行），且批次檔參數解析也會在 `,`、`=`、`;` 處截斷網址，使 `N_m3u8DL-RE` 僅收到不完整 URL 而回傳 HTTP 404。

同時，目前直接執行 `nm3u8dl` 進入互動模式時，每次都必須多按兩次 Enter 跳過選填的儲存目錄與 Referer，並在結束後額外按鍵解除 `pause`，日常操作不夠精簡；實務上僅網址與檔名屬於必填，其餘選填欄位應改由執行時附帶旗標決定是否額外詢問或直接帶值。

## What Changes

- **簡化互動模式預設流程並移除結束暫停**：
  - 不帶位置參數執行 `nm3u8dl` 時，預設僅依序詢問 2 項必填欄位（m3u8 串流網址、輸出檔名），直接套用預設儲存目錄（`D:\`）與 Referer（`https://fc2stream.tv/`）開始下載。
  - **BREAKING（互動模式行為變更）**：互動模式於執行完成或報錯結束後不再執行 `pause`，直接退出並回傳對應 exit code 回到終端機提示字元。
- **新增可選旗標控制額外輸入與直接覆寫**：
  - `-d` / `--dir` / `--save-dir`：單獨使用時於互動模式額外詢問儲存目錄（按 Enter 使用預設 `D:\`）；後方接值時（如 `nm3u8dl -d "E:\Videos"`）直接套用該目錄而不詢問。
  - `-r` / `--referer`：單獨使用時於互動模式額外詢問 Referer（按 Enter 使用預設 `https://fc2stream.tv/`）；後方接值時（如 `nm3u8dl -r "https://custom.site/"`）直接套用該 Referer 而不詢問。
  - `-a` / `--all`：同時啟用儲存目錄與 Referer 的互動詢問（等同 `-d -r`，若同時透過 `-d <val>` 或 `-r <val>` 給值則優先採用直接值）。
  - 旗標可自由組合（如 `nm3u8dl -d "E:\Videos" -r`），亦可搭配單行位置參數使用；遇到未知旗標時印出錯誤與使用說明並回傳非零 exit code。
- **新增同目錄 PowerShell 原生入口 `nm3u8dl.ps1` 並保留單行位置參數模式**：
  - 在 PowerShell 中執行 `nm3u8dl` 自動優先解析為 `nm3u8dl.ps1`，完全繞過 `cmd.exe`，完整保留含 `,`、`=`、`;`、`&`、`?`、`!`、`%` 的串流網址與空字串佔位參數 `""`。
  - 提供與 `nm3u8dl.bat` 完全一致的互動流程、旗標解析、位置參數、預設值、說明旗標（`/?`、`-h`、`--help`）、執行檔尋找與 exit code 傳遞行為。
- **強化 `nm3u8dl.bat` 原始引數解析**：
  - 改為依空白與雙引號解析 `%*` 而非直接依賴 `%~1`..`%~4`，避免直接呼叫 `nm3u8dl.bat` 時因未加引號的 `=`、`,`、`;` 截斷網址，並同步實作上述 2 步互動模式與 `-d` / `-r` / `-a` 旗標。
- **更新測試與文件**：
  - 更新與擴充 `tests/test_nm3u8dl.ps1`，涵蓋 `nm3u8dl.ps1` 與 `nm3u8dl.bat` 的雙環境測試、複雜 `MOND-002` / `START-690` 網址測試、2 步互動模式（無 `pause`）以及 `-d` / `-r` / `-a` 旗標組合與未知旗標測試。
  - 更新 `README.md`，以互動模式與旗標用法為主軸說明操作範例，同時記錄單行模式、PowerShell 雙入口機制與 ExecutionPolicy 注意事項。

## Capabilities

### New Capabilities
<!-- 無新增獨立能力，均屬於既有 m3u8-download-wrapper 的介面與跨殼層增強 -->

### Modified Capabilities
- `m3u8-download-wrapper`: 更新互動模式預設僅詢問必填的網址與檔名並移除 `pause`、新增 `-d`/`-r`/`-a` 旗標支援（開詢問與直接帶值）、新增 PowerShell 原生入口 `nm3u8dl.ps1` 以確保含 `,`、`=`、`;`、`&`、`?`、`!`、`%` 的網址在 PowerShell 與 CMD 下皆不截斷。

## Impact

- 新增專案檔案：`nm3u8dl.ps1`。
- 修改專案檔案：`nm3u8dl.bat`、`tests/test_nm3u8dl.ps1`、`README.md`。
- 無新增外部套件或編譯二進位依賴；既有 2~4 個位置參數的單行呼叫方式維持向後相容，互動模式則調整為預設 2 步詢問且結束不暫停。
