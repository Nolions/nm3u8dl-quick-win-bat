# Design

## Context

專案原同時支援位置參數模式、旗標直接帶值與 PowerShell 雙入口（動機詳見 [proposal.md](proposal.md)，更新後行為契約詳見 [specs/m3u8-download-wrapper/spec.md](specs/m3u8-download-wrapper/spec.md)）。

經決議完全移除所有命令列傳值（包含位置參數與 `-d <路徑>` / `-r <網址>` 直接帶值）並刪除 `nm3u8dl.ps1`，使專案回歸單一 `nm3u8dl.bat` 的純互動＋純開關旗標架構。

## Goals / Non-Goals

**Goals:**
- 將專案精簡回單一執行入口 `nm3u8dl.bat`（刪除 `nm3u8dl.ps1`），在 PowerShell 與 CMD 皆免額外 ExecutionPolicy 設定即可執行 `nm3u8dl`。
- 命令列只接受純布林開關旗標（`-d`/`--dir`/`--save-dir`、`-r`/`--referer`、`-a`/`--all` 與 `/?`/`-h`/`--help`），明確拒絕任何非旗標引數，徹底消除命令列 URL / 路徑截斷風險。
- 完整保留 2 步預設互動模式（無 `pause`）、空白＋雙引號安全變數處理（全程 `!VAR!` 避免 `!`、`&`、`%` 被破壞）與尾端反斜線跳脫。

**Non-Goals:**
- 不提供任何透過命令列傳遞網址、檔名、目錄或 Referer 值的方式。
- 不恢復結束後的 `pause` 暫停行為。

## Decisions

### 1. 刪除 `nm3u8dl.ps1`，回歸單一 `nm3u8dl.bat`
- **決策**：直接刪除根目錄 `nm3u8dl.ps1`，所有邏輯集中在 `nm3u8dl.bat`（維持 UTF-8 無 BOM 與 CRLF）。
- **理由**：所有使用者值（URL、檔名、目錄、Referer）一律由互動提示（`set /p`）讀取，命令列只傳短開關旗標，PowerShell 與 CMD 呼叫 `nm3u8dl.bat` 皆零引數截斷風險，也不受 PowerShell `ExecutionPolicy` 限制。

### 2. 簡化 `nm3u8dl.bat` 參數解析：純開關旗標，拒絕一切非旗標引數
- **決策**：
  - 在 `:parse_loop` 中僅接受：
    - `/?`、`-h`、`--help` → 顯示精簡說明並 `exit /b 0`。
    - `-d`、`--dir`、`--save-dir` → `set "PROMPT_DIR=1"`（不再讀取下一個 token）。
    - `-r`、`--referer` → `set "PROMPT_REFERER=1"`（不再讀取下一個 token）。
    - `-a`、`--all` → 同時設定 `PROMPT_DIR=1` 與 `PROMPT_REFERER=1`。
    - 其他以 `-` 開頭之未知旗標 → 印出 `[ERROR] 不支援的選項：!TOK!` 與使用說明並 `exit /b 1`。
    - 任何非旗標 token（例如 `nm3u8dl "https://..."`、`nm3u8dl -d "E:\Videos"`、`nm3u8dl -r "https://..."`、`nm3u8dl ""`）→ 印出 `[ERROR] 不支援從命令列直接傳入數值或位置參數。請直接執行 !SCRIPT_NAME!（可加 -d / -r / -a）由互動提示輸入。` 與使用說明並 `exit /b 1`。
  - **清理 `--help` / `-h` / `/?` 說明輸出（`:show_usage_and_exit`）**：移除單行位置參數用法、`位置參數:` 段落與所有帶值範例（包含 `-d "E:\Videos" -r` 與 `-r "https://custom.site/"`），僅保留純互動與純開關旗標範例（`nm3u8dl.bat`、`-d`、`-r`、`-d -r`、`-a`）。
- **理由**：命令列完全不攜帶任意字串值，徹底杜絕 PowerShell / CMD 特殊字元截斷問題，程式碼與說明文案皆極致精簡。

### 3. 更新 `tests/test_nm3u8dl.ps1` 與 `README.md`
- **決策**：
  - `tests/test_nm3u8dl.ps1` 驗證位置參數與旗標後帶值（`-d "E:\Videos"`、`-r "https://custom.site/"`）皆被拒絕且回傳非零 exit code、`--help` 輸出不含 `<url>`、`<save-name>`、`Videos`、`custom.site` 等帶值範例，並完整覆蓋純互動模式（含 `MOND-002`、`START-690`、`D:\My Videos\`、`-d`/`-r`/`-d -r`/`-a`）。
  - `README.md` 同步移除所有直接帶值範例與表格欄位，只說明純互動＋純開關旗標用法。

## Risks / Trade-offs

- **[既有腳本或使用者習慣於命令列直接帶入目錄/Referer/URL]** → 此為使用者明確要求的 BREAKING 簡化。緩解方式：遇到任何非旗標參數立即印出明確中文提示，引導改用 `nm3u8dl` / `nm3u8dl -d` / `nm3u8dl -r` / `nm3u8dl -d -r` 互動輸入。
