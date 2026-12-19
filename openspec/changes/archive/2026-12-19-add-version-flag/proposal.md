# Proposal

## Why

`nm3u8dl.bat` 作為 `N_m3u8DL-RE` 的包裝工具，在實際下載與混流過程中同時依賴 `N_m3u8DL-RE` 與 `ffmpeg`，但目前缺少檢視環境依賴版本的命令列選項。新增 `-v` / `--version` 旗標後，使用者可透過單一指令快速確認 `N_m3u8DL-RE` 與 `ffmpeg` 的版本及可用狀態，方便除錯與環境驗證。

## What Changes

- **新增 `-v` / `--version` 旗標**：
  - 於 `nm3u8dl.bat` 命令列旗標解析中支援 `-v` 與 `--version`（不分大小寫）。
  - 執行時不進入互動模式、不執行下載、不暫停，直接輸出兩項外部依賴工具的版本資訊並以退出碼 `0` 結束：
    - `N_m3u8DL-RE` 版本資訊（依序於腳本同目錄與系統 `PATH` 尋找 `N_m3u8DL-RE.exe`，呼叫 `--version` 並擷取第一行非空白輸出）。
    - `ffmpeg` 版本資訊（依序於腳本同目錄與系統 `PATH` 尋找 `ffmpeg.exe`，呼叫 `-version` 並僅擷取第一行非空白輸出以避免洗版）。
  - 若 `N_m3u8DL-RE` 或 `ffmpeg` 未找到（或執行後無法取得版本輸出），於對應欄位顯示明確狀態文字（如 `未找到` / `無法取得版本`），不中斷輸出且維持退出碼 `0`。
- **更新說明與文件**：
  - 更新 `nm3u8dl.bat` 的 `/?` / `-h` / `--help` 使用說明，納入 `-v` / `--version` 旗標。
  - 更新 `README.md`，補充 `-v` / `--version` 用法與輸出範例，並於前置需求中註明 `ffmpeg`。
- **擴充自動化測試**：
  - 於 `tests/test_nm3u8dl.ps1` 新增 `-v` / `--version` 測試案例（涵蓋兩者皆找到、僅同目錄存在、含空白路徑、缺少 `N_m3u8DL-RE` 或 `ffmpeg`、多行 `ffmpeg -version` 僅取第一行，以及 `--help` 包含版本旗標說明）。
- **不在本次變更範圍（Out of Scope）**：
  - 不為 `nm3u8dl.bat` 腳本本身維護獨立版本號（腳本非編譯發行產物，額外標註版本號不具實務意義）。
  - 不變更現有下載流程與傳給 `N_m3u8DL-RE` 的下載參數（例如不強制加上 `-M format=mp4`，亦不在下載前強制阻擋缺少 `ffmpeg`）。

## Capabilities

### New Capabilities
<!-- 無新增獨立能力 -->

### Modified Capabilities
- `m3u8-download-wrapper`: 新增 `-v` / `--version` 版本查詢旗標需求（輸出 `N_m3u8DL-RE`、`ffmpeg` 版本與缺失狀態），並更新說明輸出需求以列出 `-v` / `--version`。

## Impact

- 修改專案檔案：`nm3u8dl.bat`、`tests/test_nm3u8dl.ps1`、`README.md`。
- 不影響現有互動下載模式、`--save-dir` / `--referer` / `--all` 旗標與非旗標參數拒絕行為，屬完全向後相容的新增功能。
