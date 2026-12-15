# nm3u8dl-quick-win-bat

Windows `.bat` 包裝工具（`nm3u8dl.bat`），用於快速呼叫 `N_m3u8DL-RE` 下載 m3u8 串流。所有欄位值皆透過互動提示輸入（從根本避免 PowerShell / CMD 命令列截斷含 `&`、`,`、`=` 的網址），並以純開關旗標決定是否額外詢問儲存目錄與 Referer。

實際執行的等價指令格式如下：

```bat
N_m3u8DL-RE "<url>" --save-dir "<save-dir>" --save-name "<save-name>" --header "Referer: <referer>" --del-after-done
```

## 前置需求

- Windows 環境（PowerShell、Windows Terminal 或 `cmd.exe`）
- `N_m3u8DL-RE.exe` 位於 `nm3u8dl.bat` 同目錄，或已加入系統 `PATH`

## 使用方式

直接執行 `nm3u8dl`，預設**僅詢問必填的 2 個欄位**（m3u8 串流網址與輸出檔名），隨即套用預設儲存目錄 `D:\` 與預設 Referer `https://fc2stream.tv/` 開始下載，結束後直接回到終端機提示字元（不暫停）：

```powershell
nm3u8dl
```

互動流程範例：
```text
=== N_m3u8DL-RE 下載工具（互動模式） ===

請輸入 m3u8 串流網址（必填）: https://example.com/tp2nc6b6szfd_,n,.urlset/master.m3u8?t=abc&s=123
請輸入輸出檔名（必填）: MOND-002
```

### 可選旗標（純開關，決定額外詢問哪些選填欄位）

| 選項 | 作用 | 預設值（未指定或直接按 Enter） |
| --- | --- | --- |
| `-d`, `--dir`, `--save-dir` | 額外詢問儲存目錄 | `D:\` |
| `-r`, `--referer` | 額外詢問 Referer 網址 | `https://fc2stream.tv/` |
| `-a`, `--all` | 同時詢問儲存目錄與 Referer（等同 `-d -r`） | — |
| `/?`, `-h`, `--help` | 顯示使用說明 | — |

> 腳本固定會帶上 `--del-after-done`，自動補上 `Referer: ` 前綴，並正確處理路徑尾端反斜線（如 `D:\` 或 `D:\My Videos\`）的 Windows 命令列引數跳脫。

### 常用範例

```powershell
# 預設 2 步互動（URL -> 檔名，目錄與 Referer 使用預設）
nm3u8dl

# 額外詢問儲存目錄（URL -> 檔名 -> 儲存目錄）
nm3u8dl -d

# 額外詢問 Referer（URL -> 檔名 -> Referer）
nm3u8dl -r

# 全部 4 個欄位都詢問（URL -> 檔名 -> 儲存目錄 -> Referer）
nm3u8dl -d -r
# 或
nm3u8dl -a

# 檢視使用說明
nm3u8dl --help
```

## 在任意位置直接執行（加入 PATH）

若希望在任意資料夾直接輸入 `nm3u8dl`（不需切換路徑也不需輸入 `.bat`），可擇一設定：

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
3. 點擊 **「新增」** → 填入 `nm3u8dl.bat` 所在的資料夾路徑（例如 `D:\workspace\Nm3u8DL_bat_tool`）
4. 按 **「確定」** 儲存

### 方法二：複製到已在 `PATH` 中的資料夾

若 `N_m3u8DL-RE.exe` 所在資料夾已加入 `PATH`，也可以直接將 `nm3u8dl.bat` 複製過去（後續更新腳本時需記得同步複製）。

> 設定完成後請**重新開啟一個新的終端機視窗**使其生效。

## 注意事項

- 互動模式透過標準輸入讀取，貼上含 `&`、`,`、`=`、`;`、`?`、`!`、`%` 的串流網址不需任何跳脫，且會自動移除貼上或拖曳路徑時帶入的外層雙引號。
- 本工具不支援於命令列直接傳入網址、檔名或旗標數值（如 `nm3u8dl "<url>"`、`nm3u8dl -r "<referer>"`）；誤輸入時會顯示錯誤訊息並引導改用互動模式。
- 下載完成或發生錯誤後會直接結束，建議於終端機視窗（PowerShell / Windows Terminal / CMD）內執行。

## 驗證測試

專案附有不需連網的自動化驗證腳本（使用臨時編譯的 .NET mock `N_m3u8DL-RE.exe` 驗證實際 Windows 引數解析結果）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_nm3u8dl.ps1
```
