# Design

## Context

目前 `nm3u8dl.bat` 已具備純互動參數解析（`:parse_loop`）、共用執行檔解析（`:resolve_exe`）與首行擷取（`:read_first_line`）。專案根目錄下另有兩支舊參考檔 `transfer.cmd` 與 `transfer_720.cmd`，皆以 `ffmpeg.exe -hide_banner -stats -i %choice% -preset veryfast -vf scale=-1:720 -crf 28 -c:a copy %choice%.mp4` 轉檔。本設計說明如何將轉檔模式整合為 `nm3u8dl.bat -t` / `--transfer`，並解決高度自動判斷、奇數寬度編碼錯誤、含空白路徑安全處理與防覆蓋命名問題（需求見 `specs/video-transcode/spec.md` 與 `specs/m3u8-download-wrapper/spec.md`）。

## Goals / Non-Goals

**Goals:**
- 在 `nm3u8dl.bat` 內以單一 `-t` / `--transfer` 旗標切換至互動轉檔模式，重用既有 `:resolve_exe` 與無 `pause` 終端機風格。
- 透過 `ffprobe` 精準偵測影片原始高度：`> 720` 帶入 `-vf scale=-2:720`、`<= 720` 完全不帶 `-vf`；缺 `ffprobe` 或無法解析高度時以 `ffmpeg` 內建濾鏡退回，確保永遠不放大低解析度影片。
- 妥善處理含空白、引號與相對路徑的檔案輸入，並依副檔名與縮放狀態產出乾淨且不覆蓋原檔的輸出路徑。
- 移除重複的 `transfer.cmd` 與 `transfer_720.cmd`，並以完全離線的 mock 測試（`ffmpeg.exe` + `ffprobe.exe`）覆蓋所有分支。

**Non-Goals:**
- 不在 m3u8 下載完成後自動觸發轉檔，亦不變更現有下載流程與參數。
- 不開放自訂目標高度或 CRF/Preset 旗標，維持與參考腳本一致的 `veryfast` / `crf 28` / `-c:a copy` 預設。
- 不修改 `-v` / `--version` 輸出格式（維持僅顯示 `N_m3u8DL-RE` 與 `ffmpeg`）。

## Decisions

### 1. 模式切換與旗標互斥驗證
- **決定**：新增 `TRANSFER_MODE=0` 狀態變數，於 `:parse_loop` 支援不分大小寫的 `-t` 與 `--transfer`，命中後設為 `1` 並繼續掃描後續參數；待 `:parse_loop` 結束後統一檢查：
  - 若 `TRANSFER_MODE=1` 且 `PROMPT_DIR=1` 或 `PROMPT_REFERER=1`，報錯並顯示使用說明後以 `EXIT_CODE=1` 退出。
  - 若僅 `TRANSFER_MODE=1`，跳轉至 `:transfer_mode`。
- **理由**：讓 `:parse_loop` 繼續掃描可確保 `nm3u8dl -t "foo.ts"`（非法位置參數）與 `nm3u8dl -t -d` / `nm3u8dl -d -t`（任意順序的互斥旗標）都能被一致攔截。

### 2. 兩層高度偵測策略（`ffprobe` 優先 + `ffmpeg` 濾鏡退回）與 `scale=-2:720`
- **決定**：
  1. 透過共用 `:resolve_exe ffprobe FFPROBE_EXE` 尋找 `ffprobe.exe`（同目錄優先，其次 `PATH`）。
  2. 若找到 `ffprobe`，以專用子程序 `:probe_video_height` 執行：
     ```bat
     for /f "delims=" %%L in ('call "%~1" -v error -select_streams v:0 -show_entries "stream=height" -of "csv=p=0" "%~2" 2^>nul') do (
         if not defined %~3 set "%~3=%%L"
     )
     ```
     以雙引號包住 `"stream=height"` 與 `"csv=p=0"` 避免 `cmd.exe` 將 `=` 視為分隔符。
  3. 驗證擷取結果為純數字且 `> 0`（以 `for /f "delims=0123456789"` 排除 `N/A` 或非數字字元）：
     - `height > 720` → `SCALE_MODE=720`，呼叫 `ffmpeg` 帶入 `-vf "scale=-2:720"`。
     - `height <= 720` → `SCALE_MODE=none`，呼叫 `ffmpeg` **完全省略 `-vf`**。
  4. 若 `ffprobe` 不存在或無法取得有效正整數高度 → `SCALE_MODE=fallback`，呼叫 `ffmpeg` 帶入 `-vf "scale=-2:'min(720,ih)'"`。
- **為何用 `-2` 取代原腳本的 `-1`**：libx264（yuv420p）要求寬高皆須為 2 的倍數，原 `scale=-1:720` 在部分比例影片上可能算出奇數寬度導致編碼失敗；`scale=-2:720` 維持長寬比並自動對齊偶數寬度。
- **替代方案**：一律只用 `-vf "scale=-2:'min(720,ih)'"` 不查 `ffprobe` → 雖可行，但高度 `<= 720` 時仍會經過 scale 濾鏡且無法區分 `.mp4` 輸入該命名為 `_720p.mp4` 還是 `_converted.mp4`。採用 `ffprobe` 優先 + 濾鏡退回可同時滿足「`<= 720` 不帶 `-vf`」與無 `ffprobe` 環境的韌性。

### 3. 防覆蓋輸出檔名與路徑拆解
- **決定**：使用 `for %%F in ("!INPUT_FILE!") do` 拆解 `%%~dpF`（目錄）、`%%~nF`（主檔名）、`%%~xF`（副檔名）與 `%%~aF`（檔案屬性，檢查首字元非 `d` 以拒絕誤輸入資料夾路徑）：
  - 副檔名非 `.mp4`（不分大小寫）→ `!OUT_DIR!!OUT_NAME!.mp4`
  - 副檔名為 `.mp4` 且 `SCALE_MODE=720` → `!OUT_DIR!!OUT_NAME!_720p.mp4`
  - 副檔名為 `.mp4` 且 `SCALE_MODE=none` 或 `fallback` → `!OUT_DIR!!OUT_NAME!_converted.mp4`
- **呼叫 `ffmpeg` 分支**：以三個明確呼叫分支（`720` / `none` / `fallback`）取代將 `-vf "..."` 塞入單一字串變數，避免 Windows 批次檔引數展開與引號嵌套錯誤。

### 4. 測試架構擴充（`tests/test_nm3u8dl.ps1`）
- **決定**：
  - 擴充既有的暫時 mock `ffmpeg.exe`：`-version` 分支維持不變；其餘呼叫印出 `FFMPEG_INVOKED=1`、`FFMPEG_ARG_COUNT=`、`FFMPEG_ARG[i]=` 並依 `MOCK_FFMPEG_EXIT_CODE` 回傳退出碼。
  - 新增暫時編譯的 mock `ffprobe.exe`：依環境變數 `MOCK_FFPROBE_HEIGHT`（預設 `1080`，支援 `__EMPTY__` 與非數字如 `N/A`）輸出高度並回傳 `0`。
  - 擴充 `Invoke-Bat` 解析回傳 `FfmpegInvoked` 與 `FfmpegArgs`，並於暫存測試目錄建立真實的空測試檔（如 `.ts`、`.mp4`、含空白檔名）離線驗證完整轉檔流程與舊檔刪除狀態。

## Risks / Trade-offs

- **[Risk] 來源影片為直式（如 720x1280）或含旋轉 metadata 時，`stream=height` 會大於 720 並觸發縮放** → 與原 `transfer_720.cmd` 的 `scale=-1:720` 一致以影片高度為基準；若未來有直式短邊基準需求可再另行擴充。
- **[Risk] 來源為 `foo.ts` 且同目錄已存在同名 `foo.mp4` 時，`ffmpeg` 預設會詢問是否覆蓋（`[y/N]`）** → 維持 `ffmpeg` 預設安全保護（不加 `-y` 強制覆蓋），避免靜默覆寫使用者既有檔案。
- **[Risk] 使用者僅安裝精簡版 `ffmpeg.exe` 而未附 `ffprobe.exe`** → 自動退回至 `-vf "scale=-2:'min(720,ih)'"`，功能仍可正常運作且不會錯誤放大低解析度影片。
