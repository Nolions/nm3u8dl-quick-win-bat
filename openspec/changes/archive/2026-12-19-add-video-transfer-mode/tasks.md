# Tasks

## 1. Interactive Video Transfer Mode (`-t` / `--transfer`)

- [x] 1.1 在 `nm3u8dl.bat` 新增 `TRANSFER_MODE` 旗標解析（不分大小寫 `-t` / `--transfer`）與下載旗標互斥驗證（拒絕 `-t`/`--transfer` 與 `-d`/`-r`/`-a` 混用），實作 `:transfer_mode` 互動流程（檔案路徑輸入、剝除雙引號、空輸入／檔案不存在／目錄誤輸入檢查）、`:probe_video_height` 子程序（`ffprobe` 高度 `> 720` 帶入 `-vf "scale=-2:720"`、`<= 720` 不帶 `-vf`、無 `ffprobe` 或高度無效時退回 `-vf "scale=-2:'min(720,ih)'"`）、防覆蓋輸出命名（非 `.mp4` → `<stem>.mp4`、`.mp4` 且 `720` → `<stem>_720p.mp4`、`.mp4` 且 `<= 720` 或退回 → `<stem>_converted.mp4`）與 `ffmpeg` 呼叫及退出碼透傳；以本機指令測試 `nm3u8dl.bat -t` 空輸入、缺檔與互斥旗標皆回傳非零退出碼且不暫停。
- [x] 1.2 在 `tests/test_nm3u8dl.ps1` 擴充 mock `ffmpeg.exe`（非 `-version` 呼叫時輸出 `FFMPEG_INVOKED=1`、`FFMPEG_ARG[i]` 並支援 `MOCK_FFMPEG_EXIT_CODE`）並新增 mock `ffprobe.exe`（支援 `MOCK_FFPROBE_HEIGHT`），於 `Invoke-Bat` 解析 `FfmpegInvoked` / `FfmpegArgs`，補齊轉檔模式測試案例（`-t`/`--transfer` 大小寫、高度 `1080` 帶 `-vf scale=-2:720`、高度 `720` 與 `480` 不帶 `-vf`、無 `ffprobe` 或空／非數字高度退回 `-vf scale=-2:'min(720,ih)'`、`.ts`/`.MKV` 輸出 `.mp4`、`.mp4` 輸出 `_720p.mp4` 與 `_converted.mp4`、含空白與引號路徑、空輸入／不存在檔案／資料夾路徑被拒、缺 `ffmpeg` 報錯、透傳非零 `ffmpeg` 退出碼、`-t` 與 `-d`/`-r`/`-a` 互斥被拒）；執行 `powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_nm3u8dl.ps1` 驗證所有轉檔案例通過。

## 2. Cleanup, Help Usage, and Documentation

- [x] 2.1 刪除專案根目錄下重複的暫存參考檔 `transfer.cmd` 與 `transfer_720.cmd`，並於 `tests/test_nm3u8dl.ps1` 的 `Layout` 測試斷言兩者皆不存在；執行測試驗證佈局斷言通過。
- [x] 2.2 更新 `nm3u8dl.bat` 的 `:show_usage_and_exit` 輸出以納入 `-t` / `--transfer` 旗標與範例，同步更新 `tests/test_nm3u8dl.ps1` 的 `Help` 測試斷言檢查 `-t, --transfer` 存在；執行 `powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_nm3u8dl.ps1` 驗證 `Help` 測試通過。
- [x] 2.3 更新 `README.md`，補充 `-t` / `--transfer` 本機影片轉檔模式說明（自動偵測高度 `> 720` 縮放至 720p、`<= 720` 不縮放、防覆蓋命名規則、範例與前置需求中 `ffprobe.exe` 選用說明）；核對文件指令與 `nm3u8dl.bat --help` 輸出一致。

## 3. End-to-End Verification

- [x] 3.1 執行完整自動化測試套件 `powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_nm3u8dl.ps1`，確認 UTF-8 無 BOM、CRLF、專案檔案佈局、幫助說明、版本查詢、互動下載、PowerShell `PATH` 與轉檔模式全數通過（`0 failed`）。
