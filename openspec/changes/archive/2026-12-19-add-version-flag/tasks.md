# Tasks

## 1. Version Reporting Flag (`-v` / `--version`)

- [x] 1.1 在 `nm3u8dl.bat` 新增 `:parse_loop` 的 `-v` / `--version`（不分大小寫）分支、共用執行檔解析（`!SCRIPT_DIR!` 優先、其次 `PATH`）與 `:read_first_line` 子程序，於 `:show_version` 輸出 `N_m3u8DL-RE` 與 `ffmpeg` 兩項版本或 `未找到` / `無法取得版本` 狀態並以 `0` 退出；以命令列執行 `nm3u8dl.bat -v` 與 `nm3u8dl.bat --version` 驗證僅輸出兩行外部工具版本資訊、不進入互動模式且退出碼為 `0`。
- [x] 1.2 在 `tests/test_nm3u8dl.ps1` 擴充 mock `N_m3u8DL-RE.exe`（支援 `--version` 與環境變數 `MOCK_NM3U8DL_VERSION`，且版本查詢不印出 `MOCK_INVOKED=1`）並新增 mock `ffmpeg.exe`（支援 `-version` 多行輸出含 `Copyright (c)` 與環境變數 `MOCK_FFMPEG_VERSION`），加入涵蓋 `-v` / `--version`（兩者皆可用、省略 `ffmpeg` 多行後續資訊、腳本目錄含空白字元、缺 `N_m3u8DL-RE`、缺 `ffmpeg`、兩者皆缺、空輸出回傳 `無法取得版本`）的測試案例；執行 `powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_nm3u8dl.ps1` 驗證新增案例全部通過。

## 2. Help Usage and Documentation

- [x] 2.1 更新 `nm3u8dl.bat` 的 `:show_usage_and_exit` 輸出以列出 `-v` / `--version` 旗標與使用範例，並更新 `tests/test_nm3u8dl.ps1` 的 `Help` 測試斷言以驗證 `-v` / `--version` 出現於 `/?` / `-h` / `--help` 輸出中；執行 `powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_nm3u8dl.ps1` 驗證 `Help` 測試通過。
- [x] 2.2 更新 `README.md`，於前置需求補註 `ffmpeg.exe`（與 `N_m3u8DL-RE.exe` 同目錄或加入系統 `PATH`），並於可選旗標表與常用範例新增 `-v` / `--version` 與輸出範例；核對文件內容與 `nm3u8dl.bat --help` 及 `-v` 行為一致。

## 3. End-to-End Verification

- [x] 3.1 執行完整驗證腳本 `powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_nm3u8dl.ps1`，確認 UTF-8 無 BOM、CRLF、互動模式、PowerShell `PATH` 呼叫、幫助說明與版本查詢所有測試全數通過（`0 failed`）。
