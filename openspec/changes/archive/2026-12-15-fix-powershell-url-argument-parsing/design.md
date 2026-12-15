# Design

## Context

目前專案僅提供 `nm3u8dl.bat` 作為 CLI 入口（詳見既有規格 `openspec/specs/m3u8-download-wrapper/spec.md` 與本次動機 `proposal.md`）。

本次修訂同時解決兩項實務痛點：
1. **PowerShell 單行呼叫 404 截斷問題**：在 Windows PowerShell 5.1 與 PowerShell 7（預設 `$PSNativeCommandArgumentPassing = 'Windows'` 對 `.bat`/`.cmd` 仍採 Legacy 模式）下，執行 `nm3u8dl "https://.../tp2nc6b6szfd_,n,.urlset/master.m3u8?t=...&s=...&node=..." "MOND-002"` 時，PowerShell 會移除不含空白的參數雙引號再交由 `cmd.exe` 執行。`cmd.exe` 會在**進入 `nm3u8dl.bat` 第一行之前**就於未加引號的 `&` 處切斷命令（實測 `&node=...` 會直接觸發 `node.exe`），且批次檔參數拆解器也會將未加引號的 `=`、`,`、`;` 視為分隔符，導致 `N_m3u8DL-RE` 請求殘缺 URL 並收到 HTTP 404。
2. **互動模式冗餘步驟**：既有互動模式每次都強制詢問 4 個欄位並在結尾執行 `pause`。改為預設僅詢問必填的網址與檔名、由可選旗標決定是否額外詢問或直接帶入儲存目錄與 Referer、且結束後直接返回提示字元，可讓日常互動操作更俐落，同時天然避開命令列特殊字元切斷問題。

## Goals / Non-Goals

**Goals:**
- 讓互動模式預設只需 2 步（執行 `nm3u8dl` → 輸入網址 → 輸入檔名）即開始下載，並透過 `-d`/`--dir`/`--save-dir`、`-r`/`--referer`、`-a`/`--all` 彈性決定是否額外詢問或直接覆寫儲存目錄與 Referer，且結束後不再 `pause`。
- 讓使用者在 PowerShell（5.1 與 7.x）與 CMD 中皆能以單行語法 `nm3u8dl "<url>" "<save-name>" ["<save-dir>"] ["<referer>"]`（或搭配旗標）正常下載含 `,`、`=`、`;`、`&`、`?`、`!`、`%` 的串流網址，不需加 `--%` 或切換終端機。
- 讓 `nm3u8dl.ps1` 與 `nm3u8dl.bat` 在互動流程、旗標解析、位置參數、預設值、錯誤處理與 exit code 行為上完全一致。
- 強化 `nm3u8dl.bat` 對未加引號 `=`、`,`、`;` 的耐受性，並以既有 .NET mock `N_m3u8DL-RE.exe` 架構覆蓋所有新舊情境。

**Non-Goals:**
- 不引入編譯二進位（如自建 `.exe` shim）或第三方相依套件。
- 不變更預設儲存目錄（`D:\`）與預設 Referer（`https://fc2stream.tv/`）。
- 不嘗試在 `nm3u8dl.bat` 內繞過 `cmd.exe` 於進入批次檔前對未加引號 `&` 的截斷（此為作業系統外殼層前置行為，由 `nm3u8dl.ps1` 在 PowerShell 側根本解決，或由互動模式透過標準輸入避開）。

## Decisions

### 1. 採用同目錄 `nm3u8dl.ps1` + `nm3u8dl.bat` 雙入口（Dual-Shim）架構
- **決策**：在專案根目錄新增 `nm3u8dl.ps1` 與既有的 `nm3u8dl.bat` 並存。
- **理由**：
  - 當專案目錄位於 `PATH` 中時，PowerShell 的命令解析優先順序為 `ExternalScript (.ps1)` 高於 `Application (.bat)`，輸入 `nm3u8dl` 會自動執行 `nm3u8dl.ps1`，完全不經由 `cmd.exe`。
  - 在 CMD 中，`PATHEXT` 不包含 `.ps1`，輸入 `nm3u8dl` 仍自動解析為 `nm3u8dl.bat`。
  - 此為 Windows CLI 工具處理 PowerShell/CMD 雙相容的標準做法（`npm`、`pnpm`、`openspec` 皆採用成對腳本）。
- **考慮的替代方案**：
  - *僅修改 `nm3u8dl.bat`*：雖能透過互動模式避開 404，但無法解決在 PowerShell 中單行執行含 `&` 網址的截斷問題。
  - *編譯原生 `nm3u8dl.exe` shim*：會引入二進位產物與跨架構維護負擔，不適合輕量腳本工具。

### 2. 統一旗標與位置參數解析狀態機（兩腳本完全對齊）
- **決策**：`nm3u8dl.ps1` 與 `nm3u8dl.bat` 皆採用一致的單趟 token 掃描規則解析引數：
  - **說明旗標**：若任一旗標（或第一個 token）為 `/?`、`-h`、`--help`（不分大小寫），立即印出使用說明並 `exit 0`（不呼叫 `N_m3u8DL-RE`，不暫停）。
  - **可選旗標（皆不分大小寫）**：
    - `-d` / `--dir` / `--save-dir`：檢查下一個 token 是否存在且**非旗標**（不以 `-` 開頭且非 `/?`）。若存在非旗標 token，消費該 token 作為 `FLAG_SAVE_DIR`（直接覆寫值，若為非空則不再詢問目錄）；否則設定 `PROMPT_DIR=1`。
    - `-r` / `--referer`：同上規則，若下一個 token 為非旗標則消費作為 `FLAG_REFERER`，否則設定 `PROMPT_REFERER=1`。
    - `-a` / `--all`：同時設定 `PROMPT_DIR=1` 與 `PROMPT_REFERER=1`（若另以 `-d <val>` 或 `-r <val>` 提供直接值，則該欄位不重複詢問）。
    - 其他以 `-` 開頭（或 `/?` 以外的未知旗標）：印出錯誤訊息與使用說明，不呼叫執行檔，直接 `exit 1`。
  - **其餘非旗標 token 依序歸為位置參數** `POS1`（URL）、`POS2`（SAVE_NAME）、`POS3`（SAVE_DIR）、`POS4`（REFERER），同時記錄位置參數計數 `POS_COUNT`（包含明確傳入的空字串 `""`，以正確辨識 `nm3u8dl "" "only-name"` 為缺少 URL，以及 `nm3u8dl "url" "name" "" "https://ref/"` 的空目錄佔位）。
  - **模式分流與欄位優先順序**：
    - `POS_COUNT == 0` → **互動模式**：強制依序提示輸入必填的 `URL` 與 `SAVE_NAME`（去除外層雙引號；任一為空即報錯 `exit 1`）。接著僅在 `PROMPT_DIR=1` 且未透過 `-d <val>` 指定目錄時提示儲存目錄；僅在 `PROMPT_REFERER=1` 且未透過 `-r <val>` 指定 Referer 時提示 Referer。
    - `POS_COUNT >= 1` → **CLI 單行模式**：要求 `URL`（`POS1`）與 `SAVE_NAME`（`POS2`）皆非空（任一缺漏即報錯並顯示用法、`exit 1`）。`SAVE_DIR` 優先取 `FLAG_SAVE_DIR` → `POS3` →（若 `PROMPT_DIR=1` 則互動提示）→ 預設 `D:\`；`REFERER` 優先取 `FLAG_REFERER` → `POS4` →（若 `PROMPT_REFERER=1` 則互動提示）→ 預設 `https://fc2stream.tv/`。
  - **移除 `pause`**：互動模式無論成功、缺漏輸入或找不到執行檔，結束後皆不再呼叫 `pause`（或 `Read-Host` 暫停），直接回傳 `EXIT_CODE`。
- **理由**：
  - 單一狀態機同時涵蓋純 2 步互動（`nm3u8dl`）、選擇性互動（`nm3u8dl -d` / `-r` / `-a`）、半互動帶值（`nm3u8dl -d "E:\Videos" -r`）、既有 2~4 位置參數與單行混用旗標（`nm3u8dl "url" "name" -r "https://site.com/"`），行為一致且無需記憶 `""` 佔位符。
- **考慮的替代方案**：
  - *僅讓 `-d`/`-r` 當作布林開關不支援帶值*：限制了固定目錄批次下載時的便利性；採用「後接非旗標即視為值、否則開啟詢問」可同時滿足兩種情境。
  - *僅於雙擊開啟時才 `pause`*：經使用者確認終端機執行完直接返回提示字元最簡潔，一律移除 `pause` 邏輯更單純可預期。

### 3. `nm3u8dl.ps1` 實作細節（`$args`、編碼與 PS 5.1/7 反斜線跳脫）
- **決策**：
  - **不使用** `[CmdletBinding()]` 或具名 `param(...)`，直接遍歷自動變數 `$args`，避免 PowerShell 參數繫結器將 `-h`、`-d`、`-r`、`-a`、`-x` 等攔截或產生非預期的縮寫比對錯誤。
  - 呼叫 `N_m3u8DL-RE.exe` 採用原生 `& $exe $url '--save-dir' $saveDirArg '--save-name' $saveName '--header' "Referer: $referer" '--del-after-done'` 以完整保留即時進度條、ANSI 顏色、Ctrl+C 與管線輸出，並以 `exit $LASTEXITCODE` 回傳退出碼。
  - 僅在 Windows PowerShell 5.1（或 `$PSNativeCommandArgumentPassing -eq 'Legacy'`）且 `SAVE_DIR` **同時包含空白字元與尾端反斜線**（例如 `D:\My Videos\`）時，將連續尾端反斜線加倍；無空白的 `D:\` 或 PowerShell 7.3+（非 Legacy 模式）保持原樣，確保兩版 PowerShell 下 .NET `CommandLineToArgvW` 收到的永遠是精確路徑。
  - `nm3u8dl.ps1` 以 **UTF-8 with BOM** 與 **CRLF** 儲存，避免 Windows PowerShell 5.1 在繁體中文環境（CP950）誤解無 BOM UTF-8 導致提示文字亂碼。

### 4. `nm3u8dl.bat` 強化：以空白與雙引號解析 `%*`
- **決策**：在 `nm3u8dl.bat` 開頭維持 `setlocal EnableExtensions DisableDelayedExpansion`，先透過不加外層雙引號的 `set "RAW="` / `set RAW=%*` 取得完整原始引數串（已實測確認不破壞雙引號內的 `&` 且不二次展開 `%20` / `%ENVVAR%`），再以純批次狀態機依**空白/Tab 與雙引號配對**拆出所有 token，保留空引號 `""` 為獨立的空 token，並接續執行與 `nm3u8dl.ps1` 相同的旗標與位置參數解析狀態機。
- **理由**：修正 `cmd.exe` 預設 `%~1`..`%~4` 會將未加引號的 `=`、`,`、`;` 視為分隔符的問題，同時維持 CMD 雙引號保護 `&`、`!`、`%20` 與既有編碼（UTF-8 無 BOM、CRLF）的完整相容性。

### 5. 自動化測試策略
- **決策**：更新並擴充 `tests/test_nm3u8dl.ps1`（共用臨時編譯的 .NET mock `N_m3u8DL-RE.exe`）：
  1. 更新既有 `nm3u8dl.bat` 互動測試：預設無參數僅傳入 2 行 stdin（URL + 檔名）且驗證輸出不含 `pause` 提示字樣，另新增 `-d`、`-r`、`-a`、`-d <dir>`、`-r <ref>`、組合旗標與未知旗標測試。
  2. 新增 `nm3u8dl.bat` 原始引數回歸測試：未加引號之含 `=`、`,`、`;` URL（CMD 與 PowerShell 呼叫 `.bat`）以及含 `%20` URL。
  3. 新增 `nm3u8dl.ps1` 完整測試組：透過 `PATH` 呼叫 `nm3u8dl` 解析至 `.ps1`、實測 `MOND-002`（含 `,`、`=`、多組 `&`、`node=`）與 `START-690` 網址、2 步互動模式、`-d`/`-r`/`-a` 旗標（無值與帶值）、空 `""` 佔位、`D:\` 與 `D:\My Videos\`、`/?`/`-h`/`--help`、缺少必填參數、未知旗標、找不到執行檔與 exit code 傳遞。

## Risks / Trade-offs

- **[PowerShell ExecutionPolicy 限制本地 `.ps1` 執行]** → 若環境預設為 `Restricted`，執行 `nm3u8dl` 解析至 `nm3u8dl.ps1` 可能被阻擋。緩解方式：在 `README.md` 說明執行一次 `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` 放行本地腳本，並保留 `nm3u8dl.bat`（互動模式在 CMD/PowerShell 皆不受限）作為備援。
- **[直接雙擊 `nm3u8dl.bat` 執行完視窗會立即關閉]** → 移除 `pause` 後，從檔案總管雙擊 `.bat` 完成下載或報錯時視窗會直接關閉。緩解方式：使用者已明確選擇終端機體驗優先（不暫停），並在 `README.md` 註明建議於終端機執行 `nm3u8dl`。
- **[旗標後若欲傳入以 `-` 開頭的極端路徑或檔名]** → 例如 `-d -weird` 會將 `-weird` 視為下一個旗標而觸發未知旗標錯誤。緩解方式：Windows 路徑與 URL 實務上極少以 `-` 開頭，若需輸入特殊目錄仍可使用無值 `-d` 進入互動輸入避開歧義。
- **[批次檔逐字元掃描 `%*` 須保護 `!` 與效能]** → 純批次掃描超長 URL 須確保不啟用未保護的 `EnableDelayedExpansion` 以免吃掉 `!`。緩解方式：全程維持 `DisableDelayedExpansion` 或以安全子程序/索引處理，並透過自動化測試驗證含 `!`、`&`、`=`、`,`、`;`、`%20` 的超長 URL 精確通過。
