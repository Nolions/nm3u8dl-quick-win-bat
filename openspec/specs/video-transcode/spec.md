# video-transcode Specification

## Purpose

於 `nm3u8dl.bat` 內提供本機影片互動轉檔模式（`-t` / `--transfer`），透過 `ffmpeg` 將本機影片轉為 H.264 MP4，僅針對高度超過 720p 的影片自動縮放至 720p，同時避免覆蓋原始檔案。

## Requirements

### Requirement: 互動轉檔模式啟動與輸入路徑驗證
當以 `-t` 或 `--transfer`（不分大小寫）執行時，`nm3u8dl.bat` SHALL 進入本機影片互動轉檔模式，提示使用者輸入必填的來源檔案路徑並自動剝除外層雙引號；若輸入為空、檔案不存在或輸入為資料夾，SHALL 顯示明確錯誤並以非零退出碼結束，不呼叫 `ffmpeg` 或 `N_m3u8DL-RE`，且結束前不暫停。

#### Scenario: 轉檔模式僅詢問檔案路徑並呼叫 ffmpeg
- **WHEN** 使用者執行 `nm3u8dl.bat -t`（或 `--transfer`）並輸入已存在的影片檔案路徑
- **THEN** 腳本僅提示輸入檔案路徑，呼叫 `ffmpeg` 而不呼叫 `N_m3u8DL-RE`，結束前不暫停，並以退出碼 0 結束

#### Scenario: 轉檔模式正確處理含空白與外層雙引號的檔案路徑
- **WHEN** 使用者執行 `nm3u8dl.bat -t` 並輸入含引號與空白的現有檔案路徑 `"D:\My Videos\sample clip.ts"`
- **THEN** 腳本剝除外層雙引號，將完整路徑 `D:\My Videos\sample clip.ts` 傳給 `ffprobe` 與 `ffmpeg`，並輸出至 `D:\My Videos\sample clip.mp4`

#### Scenario: 轉檔模式拒絕空白輸入、不存在檔案或資料夾路徑
- **WHEN** 使用者執行 `nm3u8dl.bat --transfer` 並輸入空白行、不存在的檔案路徑或資料夾路徑
- **THEN** 腳本印出明確錯誤訊息，不呼叫 `ffmpeg` 或 `N_m3u8DL-RE`，不暫停，並以非零退出碼結束

### Requirement: 依來源影片高度自動決定是否縮放至 720p
在轉檔模式下，`nm3u8dl.bat` SHALL 透過 `ffprobe`（依腳本同目錄優先、其次系統 `PATH` 尋找）讀取第一個視訊軌的高度；當高度大於 720 時 SHALL 傳入 `-vf scale=-2:720` 給 `ffmpeg`，高度小於或等於 720 時 SHALL 省略 `-vf` 參數，當 `ffprobe` 不存在或無法取得有效正整數高度時 SHALL 退回使用 `-vf scale=-2:'min(720,ih)'`。

#### Scenario: 高度超過 720p 的影片自動縮放至 720p
- **WHEN** 使用者轉檔既有影片且 `ffprobe` 回報高度為 `1080`
- **THEN** `ffmpeg` 會收到 `-vf` 與 `scale=-2:720`，並搭配 `-hide_banner`、`-stats`、`-i`、`<input>`、`-preset`、`veryfast`、`-crf`、`28`、`-c:a`、`copy` 與 `<output>`

#### Scenario: 高度小於或等於 720p 的影片不帶入縮放濾鏡
- **WHEN** 使用者轉檔既有影片且 `ffprobe` 回報高度為 `720` 或 `480`
- **THEN** `ffmpeg` 會收到 `-hide_banner`、`-stats`、`-i`、`<input>`、`-preset`、`veryfast`、`-crf`、`28`、`-c:a`、`copy` 與 `<output>`，且不包含任何 `-vf` 參數

#### Scenario: 缺少 ffprobe 或無法解析高度時退回 ffmpeg 內建濾鏡表達式
- **WHEN** 使用者轉檔既有影片時，腳本同目錄與 `PATH` 皆找不到 `ffprobe`（或 `ffprobe` 回傳空值／非數字輸出）
- **THEN** `ffmpeg` 會收到 `-vf` 與 `scale=-2:'min(720,ih)'`，確保僅縮小超過 720p 的影片且不放大低解析度影片

### Requirement: 防覆蓋輸出檔名規則
在轉檔模式下，`nm3u8dl.bat` SHALL 將輸出 MP4 檔案寫入與來源檔案相同的目錄：當來源副檔名非 `.mp4`（不分大小寫）時輸出為 `<原檔名>.mp4`；當來源副檔名已為 `.mp4` 且經 `ffprobe` 判定高度大於 720 時輸出為 `<原檔名>_720p.mp4`；當來源副檔名已為 `.mp4` 且高度小於或等於 720 或處於 `ffprobe` 退回模式時輸出為 `<原檔名>_converted.mp4`。

#### Scenario: 非 MP4 來源檔案輸出為同目錄同名 mp4
- **WHEN** 使用者轉檔 `E:\Clips\movie.ts`（或 `E:\Clips\movie.MKV`），無論影片高度為何
- **THEN** 傳給 `ffmpeg` 的輸出路徑為 `E:\Clips\movie.mp4`

#### Scenario: 高度超過 720p 的 MP4 來源檔案輸出為 _720p.mp4
- **WHEN** 使用者轉檔 `E:\Clips\movie.mp4`（或 `E:\Clips\movie.MP4`）且 `ffprobe` 回報高度為 `1080`
- **THEN** 傳給 `ffmpeg` 的輸出路徑為 `E:\Clips\movie_720p.mp4`

#### Scenario: 高度 720p 以下或退回模式的 MP4 來源檔案輸出為 _converted.mp4
- **WHEN** 使用者轉檔 `E:\Clips\movie.mp4` 且 `ffprobe` 回報高度為 `720`（或無法使用 `ffprobe`）
- **THEN** 傳給 `ffmpeg` 的輸出路徑為 `E:\Clips\movie_converted.mp4`

### Requirement: FFmpeg 執行與退出碼透傳
在轉檔模式下，`nm3u8dl.bat` SHALL 依腳本同目錄優先、其次系統 `PATH` 尋找 `ffmpeg`，找不到時 SHALL 顯示明確錯誤並以非零退出碼結束；找到時 SHALL 以 `-hide_banner -stats -i <input> -preset veryfast`（視條件加上 `-vf`）`-crf 28 -c:a copy <output>` 呼叫 `ffmpeg`，並將 `ffmpeg` 的退出碼原樣透傳給呼叫端且不暫停。

#### Scenario: 找不到 ffmpeg 時中止轉檔並回報錯誤
- **WHEN** 使用者執行 `nm3u8dl.bat -t` 並輸入既有檔案路徑，但腳本同目錄與系統 `PATH` 皆無 `ffmpeg`
- **THEN** 腳本印出找不到 `ffmpeg` 的錯誤訊息，不暫停，並以非零退出碼結束

#### Scenario: 透傳 ffmpeg 的非零退出碼
- **WHEN** 轉檔過程中 `ffmpeg` 以非零退出碼（例如 `17`）結束
- **THEN** `nm3u8dl.bat` 以相同的退出碼（`17`）結束且不暫停
