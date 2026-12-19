# Proposal

## Why

目前專案目錄中有兩支獨立的參考腳本（`transfer.cmd` 與 `transfer_720.cmd`）負責以 `ffmpeg` 將影片轉檔為 H.264 MP4，不僅與 `nm3u8dl.bat` 分離維護，且缺乏路徑引號處理、檔名覆蓋保護（直接輸出成 `%choice%.mp4`）與解析度自動判斷能力。將轉檔功能整合進單一入口 `nm3u8dl.bat`（`-t` / `--transfer`），並自動依據影片原始高度決定是否縮放至 720p，可統一工具操作體驗並移除重複的舊腳本。

## What Changes

- **於 `nm3u8dl.bat` 新增 `-t` / `--transfer` 互動轉檔模式**：
  - 支援不分大小寫的 `-t` 與 `--transfer` 旗標，進入互動式本機影片轉檔流程（不詢問串流網址與 Referer、不呼叫 `N_m3u8DL-RE`、結束後不暫停）。
  - 互動提示輸入來源檔案路徑（必填），自動剝除貼上或拖曳路徑時帶入的外層雙引號，並驗證路徑非空且檔案存在；若為空或檔案不存在則印出明確錯誤並以非零退出碼結束。
  - 若 `-t` / `--transfer` 與下載專用旗標（`-d` / `--dir` / `--save-dir`、`-r` / `--referer`、`-a` / `--all`）同時指定，拒絕執行並顯示清楚的互斥錯誤訊息與使用說明，以非零退出碼退出。
- **依影片原始高度自動決定是否縮放至 720p**：
  - 優先使用 `ffprobe`（依腳本同目錄優先、其次系統 `PATH` 尋找）讀取來源影片第一個視訊軌的高度（`height`）：
    - 當高度 `> 720`：呼叫 `ffmpeg` 時帶入 `-vf scale=-2:720`（維持長寬比並確保寬度為 2 的倍數，避免 `scale=-1:720` 出現奇數寬度編碼失敗）。
    - 當高度 `<= 720`：呼叫 `ffmpeg` 時**不帶入 `-vf` 縮放參數**，保留原始解析度。
  - 若 `ffprobe` 不存在或無法取得有效高度，自動退回使用 `ffmpeg` 內建濾鏡 `-vf "scale=-2:'min(720,ih)'"`，確保仍只縮小超過 720p 的影片且不放大低於 720p 的影片。
  - 固定套用參考腳本的壓縮參數：`-hide_banner -stats -i "<input>" -preset veryfast [視條件帶入 -vf ...] -crf 28 -c:a copy "<output>"`，並透傳 `ffmpeg` 退出碼。
- **乾淨輸出檔名規則（避免覆蓋原檔）**：
  - 輸出檔與來源檔位於相同目錄。
  - 若來源副檔名非 `.mp4`（不分大小寫，如 `.ts`、`.mkv`）：輸出為 `<原檔名>.mp4`。
  - 若來源副檔名已為 `.mp4`（不分大小寫）：
    - 判定高度 `> 720` 並縮放至 720p 時：輸出為 `<原檔名>_720p.mp4`。
    - 高度 `<= 720` 或退回模式未強制標記 720p 時：輸出為 `<原檔名>_converted.mp4`。
- **移除暫存參考腳本並同步更新測試與文件**：
  - 刪除專案根目錄下的 `transfer.cmd` 與 `transfer_720.cmd`。
  - 更新 `nm3u8dl.bat` 的 `--help` 使用說明，納入 `-t` / `--transfer` 說明與範例。
  - 擴充 `tests/test_nm3u8dl.ps1`（新增 mock `ffprobe.exe` 與 `ffmpeg.exe` 轉檔參數錄製）驗證各種高度判斷、退回機制、命名規則、含空白路徑、缺檔與互斥旗標情境。
  - 更新 `README.md` 補充 `-t` / `--transfer` 轉檔模式說明與前置需求（`ffprobe.exe` 選用說明）。
- **不在本次變更範圍（Out of Scope）**：
  - 不在一般下載模式結束後自動串接轉檔，亦不修改現有 m3u8 下載指令參數。

## Capabilities

### New Capabilities
- `video-transcode`: `nm3u8dl.bat` 的本機影片互動轉檔能力（`-t` / `--transfer`），負責檔案路徑驗證、高度自動偵測（`> 720` 縮放至 720p、`<= 720` 不帶縮放濾鏡、缺 `ffprobe` 時以 `ffmpeg` 濾鏡表達式退回）、安全防覆蓋輸出命名、以及 `ffmpeg` 呼叫與退出碼透傳。

### Modified Capabilities
- `m3u8-download-wrapper`: 更新命令列幫助說明與旗標驗證規則，將 `-t` / `--transfer` 納入 `--help` 輸出，並拒絕將 `-t` / `--transfer` 與下載專用旗標（`-d`/`-r`/`-a`）混用。

## Impact

- 刪除檔案：`transfer.cmd`、`transfer_720.cmd`。
- 修改檔案：`nm3u8dl.bat`、`tests/test_nm3u8dl.ps1`、`README.md`。
- 不影響現有互動下載模式（`nm3u8dl`、`-d`、`-r`、`-a`）與 `-v` / `--version` 行為，完全向後相容。
