# nm3u8dl-quick-win-bat

Windows `.bat` 包裝工具（`nm3u8dl.bat`），用於快速呼叫 `N_m3u8DL-RE` 下載 m3u8 串流，並內建以 `ffmpeg` 為主的本機影片互動轉檔模式（`-t` / `--transfer`）。所有欄位值皆透過互動提示輸入（從根本避免 PowerShell / CMD 命令列截斷含 `&`、`,`、`=` 的網址），並以純開關旗標決定額外提示或切換模式。

實際執行的等價指令格式如下：

```bat
N_m3u8DL-RE "<url>" --save-dir "<save-dir>" --save-name "<save-name>" --header "Referer: <referer>" --del-after-done
```

## 前置需求

使用本工具前，請先準備好以下環境與執行檔：

1. **Windows 環境**：PowerShell、Windows Terminal 或 `cmd.exe`。
2. **`N_m3u8DL-RE`（必要）**：核心下載工具
   - 前往 [N_m3u8DL-RE GitHub Releases](https://github.com/nilaoda/N_m3u8DL-RE/releases) 下載 Windows 版本並解壓縮取得 `N_m3u8DL-RE.exe`。
   - 將 `N_m3u8DL-RE.exe` 放在 `nm3u8dl.bat` 同目錄，或將其所在資料夾加入系統 `PATH`。
3. **`ffmpeg`（必要）**：供 `N_m3u8DL-RE` 合併分段、影音混流與 `-t` 本機轉檔模式使用
   - 可透過 `winget install Gyan.FFmpeg` 安裝，或前往 [FFmpeg 官網](https://ffmpeg.org/download.html) 下載 Windows 版本取得 `ffmpeg.exe`（標準安裝包會一併附帶 `ffprobe.exe`）。
   - 同樣放在 `nm3u8dl.bat` 同目錄，或加入系統 `PATH`。
   - `ffprobe.exe`（選用，建議一併保留）：供 `-t` 轉檔模式精準讀取影片高度；若環境未安裝 `ffprobe.exe`，仍會自動退回使用 `ffmpeg` 內建濾鏡避免放大低解析度影片。

> **確認環境是否就緒**：準備完成後執行 `nm3u8dl -v`（或 `nm3u8dl.bat -v`），兩行皆顯示版本號（而非 `未找到`）即表示設定成功。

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
| `-t`, `--transfer` | 進入本機影片轉檔模式（不可與 `-d` / `-r` / `-a` 同時使用） | — |
| `-v`, `--version` | 顯示 `N_m3u8DL-RE` 與 `ffmpeg` 版本並退出 | — |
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

# 進入本機影片轉檔模式（互動輸入檔案路徑，支援拖曳）
nm3u8dl -t
# 或
nm3u8dl --transfer

# 檢視 N_m3u8DL-RE 與 ffmpeg 版本（確認環境依賴）
nm3u8dl -v
# 或
nm3u8dl --version

# 檢視使用說明
nm3u8dl --help
```

### 本機影片轉檔模式（`-t` / `--transfer`）

執行 `nm3u8dl -t`（或 `--transfer`）可對本機影片進行 H.264 MP4 轉檔（固定使用 `-preset veryfast -crf 28 -c:a copy`），支援直接拖曳檔案進終端機（自動去除外層雙引號）：

```text
=== ffmpeg 影片轉檔模式（互動模式） ===

請輸入要轉檔的影片檔案路徑（必填）: "D:\My Videos\sample clip.ts"
```

- **自動高度判斷**：
  - 透過 `ffprobe` 偵測影片高度：**`> 720p`** 自動加上 `-vf "scale=-2:720"`（維持比例並確保偶數寬度）；**`<= 720p`** 完全不帶 `-vf`，保留原始解析度。
  - 若找不到 `ffprobe`，自動退回 `-vf "scale=-2:'min(720,ih)'"`，僅縮小超過 720p 的影片、不放大低解析度影片。
- **防覆蓋輸出命名**（輸出於與來源檔相同的目錄）：
  - 非 `.mp4` 來源檔（如 `.ts`、`.mkv`）→ `<原檔名>.mp4`
  - `.mp4` 來源檔且高度 `> 720p` → `<原檔名>_720p.mp4`
  - `.mp4` 來源檔且高度 `<= 720p`（或退回模式）→ `<原檔名>_converted.mp4`

`-v` / `--version` 輸出範例（若其中一項工具未安裝則顯示 `未找到`，不中斷執行）：
```text
N_m3u8DL-RE: 0.3.0+ea9de55eacbd5e9dabf8dd92f5991ab1a37d80f2
ffmpeg: ffmpeg version 8.1.2-essentials_build-www.gyan.dev Copyright (c) 2000-2026 the FFmpeg developers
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

專案附有不需連網的自動化驗證腳本（使用臨時編譯的 .NET mock `N_m3u8DL-RE.exe`、`ffmpeg.exe` 與 `ffprobe.exe` 驗證實際 Windows 引數解析、版本查詢與轉檔流程）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_nm3u8dl.ps1
```
