# Proposal

## Why

在命令列中直接傳入 m3u8 串流網址或旗標值（例如 `nm3u8dl "<url>"`、`nm3u8dl -r "<referer>"`、`nm3u8dl -d "<dir>"`）容易因特殊字元（`&`、`,`、`=`、`;`）在不同終端機（PowerShell / CMD）產生引數截斷或誤判為指令分隔符而觸發 404，且為相容單行語法必須額外維護 `nm3u8dl.ps1` 與處理 PowerShell ExecutionPolicy。既然實務上串流網址與輸出檔名皆為必填，全面改為互動式輸入，並讓命令列旗標單純作為「決定是否額外詢問選填欄位」的開關，即可從根本消除所有命令列特殊字元截斷風險，讓工具回歸單純可靠的單一 `nm3u8dl.bat`。

## What Changes

- **BREAKING（移除位置參數模式與旗標直接帶值）**：移除單行位置參數模式（如 `nm3u8dl "<url>" "<save-name>"`）以及 `-d <路徑>`、`-r <網址>` 的直接帶值功能；若使用者在命令列傳入任何非旗標引數，腳本將拒絕執行、印出明確錯誤訊息與使用說明，不呼叫 `N_m3u8DL-RE`，回傳非零 exit code。
- **BREAKING（移除 `nm3u8dl.ps1`）**：刪除 `nm3u8dl.ps1`，專案回歸單一 `nm3u8dl.bat` 入口，免除 PowerShell `ExecutionPolicy` 設定與雙腳本維護成本。
- **純互動模式＋純開關旗標**：
  - 直接執行 `nm3u8dl` 進入互動模式，依序提示必填的 m3u8 串流網址與輸出檔名，套用預設儲存目錄（`D:\`）與預設 Referer（`https://fc2stream.tv/`），結束後直接退出（不 `pause`）。
  - `-d` / `--dir` / `--save-dir`：開啟互動詢問儲存目錄（不接受後方帶值）。
  - `-r` / `--referer`：開啟互動詢問 Referer（不接受後方帶值）。
  - `-a` / `--all`：同時開啟詢問儲存目錄與 Referer（等同 `-d -r`）。
  - `/?` / `-h` / `--help`：顯示精簡版互動說明與範例（不含位置參數與旗標帶值範例），以 0 退出。
- **更新自動化測試與文件**：
  - 更新 `tests/test_nm3u8dl.ps1` 與 `README.md`，覆蓋純互動模式、純開關旗標、非旗標引數被拒（含位置參數與 `-d <路徑>` / `-r <網址>`）以及 `--help` 輸出驗證。

## Capabilities

### New Capabilities
<!-- 無新增獨立能力 -->

### Modified Capabilities
- `m3u8-download-wrapper`: 移除位置參數下載模式、旗標直接帶值與 PowerShell 雙入口（`nm3u8dl.ps1`），改為單一 `nm3u8dl.bat` 純互動模式搭配純開關旗標（`-d`/`-r`/`-a`），並拒絕任何非旗標命令列引數。

## Impact

- 刪除專案檔案：`nm3u8dl.ps1`。
- 修改專案檔案：`nm3u8dl.bat`、`tests/test_nm3u8dl.ps1`、`README.md`。
- 使用者影響：所有欄位值（網址、檔名、選填儲存目錄與 Referer）一律由互動提示輸入，命令列僅接受純開關旗標（`-d`、`-r`、`-a`、`-h`/`--help`/`/?`）。
