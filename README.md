# nm3u8dl-quick-win-bat

Windows 命令列包裝工具（`nm3u8dl.ps1` + `nm3u8dl.bat`），用於快速呼叫 `N_m3u8DL-RE` 下載 m3u8 串流。同時支援 **Windows PowerShell（5.1 / 7）** 與 **CMD**，提供精簡 2 步互動模式、可選旗標與單行位置參數呼叫，並為儲存目錄與 Referer 提供固定預設值。

實際執行的等價指令格式如下：

```bat
N_m3u8DL-RE "<url>" --save-dir "<save-dir>" --save-name "<save-name>" --header "Referer: <referer>" --del-after-done
```

## 前置需求

- Windows 環境（PowerShell 或 `cmd.exe`）
- `N_m3u8DL-RE.exe` 位於本工具同目錄，或已加入系統 `PATH`
- 若在 PowerShell 中首次執行本機 `.ps1` 腳本遇到執行原則阻擋，執行一次以下指令即可放行：
  ```powershell
  Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
  ```

## 雙入口解析機制（PowerShell 與 CMD）

本專案同時提供 `nm3u8dl.ps1` 與 `nm3u8dl.bat`，將資料夾加入 `PATH` 後在任意終端機直接輸入 `nm3u8dl` 即可：

- **PowerShell**：自動優先解析至 `nm3u8dl.ps1`，完全繞過 `cmd.exe`，即使串流網址包含 `,`、`=`、`;`、`&`、`!`、`%` 也不會截斷或出現 404。
- **CMD（命令提示字元）**：自動解析至 `nm3u8dl.bat`，完整支援雙引號網址與未加引號的 `=`、`,`、`;`。

## 使用範例

### 1. 互動模式（推薦日常用法）

不帶位置參數執行 `nm3u8dl`，預設**僅詢問必填的 2 個欄位**（網址與檔名），隨即套用預設儲存目錄 `D:\` 與預設 Referer `https://fc2stream.tv/` 開始下載，結束後直接回到終端機提示字元（不暫停）：

```powershell
nm3u8dl
```

流程範例：
```text
=== N_m3u8DL-RE 下載工具（互動模式） ===

請輸入 m3u8 串流網址（必填）: https://example.com/tp2nc6b6szfd_,n,.urlset/master.m3u8?t=abc&s=123
請輸入輸出檔名（必填）: MOND-002
```

#### 使用選項決定額外詢問或直接指定

| 選項 | 單獨使用（開啟互動詢問） | 後方帶值（直接覆寫不詢問） | 預設值 |
| --- | --- | --- | --- |
| `-d`, `--dir`, `--save-dir` | 額外詢問儲存目錄（按 Enter 用預設） | 直接套用指定儲存目錄 | `D:\` |
| `-r`, `--referer` | 額外詢問 Referer（按 Enter 用預設） | 直接套用指定 Referer | `https://fc2stream.tv/` |
| `-a`, `--all` | 同時詢問儲存目錄與 Referer（等同 `-d -r`） | — | — |

互動模式搭配選項範例：

```powershell
# 額外詢問儲存目錄（URL -> 檔名 -> 儲存目錄）
nm3u8dl -d

# 額外詢問 Referer（URL -> 檔名 -> Referer）
nm3u8dl -r

# 全部 4 個欄位都詢問（URL -> 檔名 -> 儲存目錄 -> Referer）
nm3u8dl -a
# 或
nm3u8dl -d -r

# 直接指定儲存目錄，只互動詢問 URL 與檔名
nm3u8dl -d "E:\Videos"

# 直接指定儲存目錄，互動詢問 URL、檔名與 Referer
nm3u8dl -d "E:\Videos" -r

# 直接指定 Referer，只互動詢問 URL 與檔名
nm3u8dl -r "https://custom.site/"
```

> 互動模式會自動移除貼上或拖曳路徑時帶入的外層雙引號，且貼上含 `&`、`,`、`=`、`?`、`!` 的網址不需額外跳脫。

### 2. 單行命令列模式（CLI）

```bat
nm3u8dl "<url>" "<save-name>" ["<save-dir>"] ["<referer>"] [選項]
```

| 位置 | 參數 | 是否必填 | 預設值 | 對應 `N_m3u8DL-RE` 參數 |
| --- | --- | --- | --- | --- |
| 1 | `<url>` | 必填 | 無 | 串流網址 |
| 2 | `<save-name>` | 必填 | 無 | `--save-name "<save-name>"` |
| 3 | `<save-dir>` | 選填 | `D:\` | `--save-dir "<save-dir>"` |
| 4 | `<referer>` | 選填 | `https://fc2stream.tv/` | `--header "Referer: <referer>"`（自動補上 `Referer: `） |

> 腳本固定會帶上 `--del-after-done`，並自動處理路徑尾端反斜線（如 `D:\` 或 `D:\My Videos\`）的 Windows 命令列引數跳脫。

單行模式範例：

```powershell
# 僅帶入必填的網址與檔名（PowerShell 可直接帶含 ,、=、& 的網址）
nm3u8dl "https://example.com/tp2nc6b6szfd_,n,.urlset/master.m3u8?t=1&s=2&node=abc=" "MOND-002"

# 自訂全部四個位置參數
nm3u8dl "https://example.com/live/master.m3u8" "clip-01" "E:\Downloads" "https://example.com/"

# 僅自訂儲存目錄（沿用預設 Referer）
nm3u8dl "https://example.com/master.m3u8" "clip-02" "E:\Videos"

# 保留預設儲存目錄 D:\，只覆寫 Referer（使用 -r 旗標或空字串佔位皆可）
nm3u8dl "https://example.com/master.m3u8" "clip-03" -r "https://custom.site/"
nm3u8dl "https://example.com/master.m3u8" "clip-03" "" "https://custom.site/"

# 檢視使用說明（亦支援 /? 與 -h）
nm3u8dl --help
```

## 在任意位置直接執行（加入 PATH）

若希望在任意資料夾直接輸入 `nm3u8dl`（不需切換路徑也不需輸入副檔名），可擇一設定：

### 方法一：將本專案資料夾加入使用者 `PATH`（推薦）

**使用 PowerShell**（於本專案根目錄執行）：

```powershell
$dir = (Get-Location).Path
$p = [Environment]::GetEnvironmentVariable('Path', 'User')
if (($p -split ';') -notcontains $dir) {
    [Environment]::SetEnvironmentVariable('Path', ($p.TrimEnd(';') + ';' + $dir), 'User')
}
```

**或使用 Windows 圖形介面**：
1. 按 `Win` 鍵，搜尋並開啟 **「編輯帳戶的環境變數」**
2. 在「使用者變數」中選取 `Path` → 點擊 **「編輯」**
3. 點擊 **「新增」** → 填入本專案資料夾路徑（例如 `D:\workspace\Nm3u8DL_bat_tool`）
4. 按 **「確定」** 儲存

### 方法二：複製到已在 `PATH` 中的資料夾

若 `N_m3u8DL-RE.exe` 所在資料夾已加入 `PATH`，請將 `nm3u8dl.ps1` 與 `nm3u8dl.bat` **一併複製**過去（後續更新腳本時需記得同步複製）。

> 設定完成後請**重新開啟一個新的終端機視窗**使其生效。

## 注意事項

- 在 **PowerShell** 中建議直接輸入 `nm3u8dl`（不要加上 `.bat` 副檔名），才會走 `nm3u8dl.ps1` 避開 `cmd.exe` 對 `&` 的截斷。若刻意在 PowerShell 呼叫 `nm3u8dl.bat` 且網址含 `&`，請加上停止解析符號 `--%`（例如 `nm3u8dl.bat --% "https://...?a=1&b=2" "clip-01"`）。
- 在 **CMD** 中使用單行模式且網址包含 `&` 時，務必以雙引號包覆網址。
- 互動模式於下載完成或發生錯誤後直接退出，建議於終端機視窗（PowerShell / Windows Terminal / CMD）內執行。

## 驗證測試

專案附有不需連網的自動化驗證腳本（使用臨時編譯的 .NET mock `N_m3u8DL-RE.exe` 同時驗證 `nm3u8dl.bat` 與 `nm3u8dl.ps1` 的實際 Windows 引數解析結果）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_nm3u8dl.ps1
```
