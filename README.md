# nm3u8dl-quick-win-bat

Windows `.bat` 包裝工具（`nm3u8dl.bat`），用於快速呼叫 `N_m3u8DL-RE` 下載 m3u8 串流。所有雙引號參數都可透過位置參數或互動提示帶入，並為儲存目錄與 Referer 提供固定預設值。

實際執行的等價指令格式如下：

```bat
N_m3u8DL-RE "<url>" --save-dir "<save-dir>" --save-name "<save-name>" --header "Referer: <referer>" --del-after-done
```

## 前置需求

- Windows 環境（`cmd.exe`）
- `N_m3u8DL-RE.exe` 位於 `nm3u8dl.bat` 同目錄，或已加入系統 `PATH`

## 參數順序與預設值

```bat
nm3u8dl.bat "<url>" "<save-name>" ["<save-dir>"] ["<referer>"]
```

| 位置 | 參數 | 是否必填 | 預設值 | 對應 `N_m3u8DL-RE` 參數 |
| --- | --- | --- | --- | --- |
| 1 | `<url>` | 必填 | 無 | 串流網址 |
| 2 | `<save-name>` | 必填 | 無 | `--save-name "<save-name>"` |
| 3 | `<save-dir>` | 選填 | `D:\` | `--save-dir "<save-dir>"` |
| 4 | `<referer>` | 選填 | `https://fc2stream.tv/` | `--header "Referer: <referer>"`（自動補上 `Referer: `） |

> 腳本固定會帶上 `--del-after-done`，並自動處理路徑尾端反斜線（如 `D:\` 或 `D:\My Videos\`）的 Windows 命令列引數跳脫。

## 使用範例

### 1. 命令列模式（CLI）

僅帶入必填的網址與檔名（使用預設路徑 `D:\` 與預設 Referer `https://fc2stream.tv/`）：

```bat
nm3u8dl.bat "https://example.com/live/master.m3u8" "test_001"
```

自訂全部四個參數：

```bat
nm3u8dl.bat "https://example.com/live/master.m3u8" "test_001" "E:\Downloads" "https://example.com/"
```

僅自訂儲存目錄（沿用預設 Referer）：

```bat
nm3u8dl.bat "https://example.com/live/master.m3u8" "test_001" "E:\Videos"
```

保留預設儲存目錄 `D:\`，只覆寫 Referer（第 3 參數傳入空字串 `""`）：

```bat
nm3u8dl.bat "https://example.com/live/master.m3u8" "test_001" "" "https://custom.site/"
```

檢視使用說明：

```bat
nm3u8dl.bat --help
```

（亦支援 `/?` 與 `-h`）

### 2. 互動輸入模式（雙擊或無參數執行）

直接雙擊 `nm3u8dl.bat`，或在終端機不帶任何參數執行：

```bat
nm3u8dl.bat
```

腳本會依序提示輸入：
1. m3u8 串流網址（必填）
2. 輸出檔名（必填）
3. 儲存目錄（選填，直接按 Enter 套用預設 `D:\`）
4. Referer 網址（選填，直接按 Enter 套用預設 `https://fc2stream.tv/`）

互動模式會自動移除貼上或拖曳路徑時帶入的外層雙引號，並在執行結束後暫停（`pause`）以保留畫面輸出。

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
3. 點擊 **「新增」** → 填入 `nm3u8dl.bat` 所在的資料夾路徑（例如 `D:\workspace\nm3u8dl-quick-win-bat`）
4. 按 **「確定」** 儲存

### 方法二：複製到已在 `PATH` 中的資料夾

若 `N_m3u8DL-RE.exe` 所在資料夾已加入 `PATH`，也可以直接將 `nm3u8dl.bat` 複製過去（後續更新腳本時需記得同步複製）。

> 設定完成後請**重新開啟一個新的終端機視窗**使其生效，之後即可在任意位置直接執行：
> ```bat
> nm3u8dl "https://example.com/live/master.m3u8" "test_001"
> ```

## 注意事項

- 在命令列模式執行時，若網址包含 `&` 字元（例如帶有多組 query string 的網址），**務必以雙引號包覆網址**，避免 `cmd.exe` 在進入腳本前將 `&` 誤判為指令分隔符。
- 互動輸入模式透過 `set /p` 讀取，貼上含 `&`、`?`、`=`、`!` 的網址時不需要額外跳脫。

## 驗證測試

專案附有不需連網的自動化驗證腳本（使用臨時編譯的 .NET mock `N_m3u8DL-RE.exe` 驗證實際 Windows 引數解析結果）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_nm3u8dl.ps1
```
