# Tasks

## 1. 新增 PowerShell 原生入口 `nm3u8dl.ps1` 與對應測試及文件

- [x] 1.1 建立 `nm3u8dl.ps1`（UTF-8 with BOM、CRLF），以 `$args` 實作統一旗標與位置參數解析（支援 2 步預設互動模式、`-d`/`--dir`/`--save-dir`、`-r`/`--referer`、`-a`/`--all` 之無值開詢問與帶值直接覆寫、未知旗標報錯、`/?`/`-h`/`--help`、2~4 位置參數與空 `""` 佔位、移除結束 `pause`、同目錄/PATH 執行檔尋找、PS 5.1/7 尾端反斜線跳脫與 `$LASTEXITCODE` 傳遞），並驗證檔案編碼與 PowerShell 語法檢查無錯誤。
- [x] 1.2 在 `tests/test_nm3u8dl.ps1` 新增 `nm3u8dl.ps1` 與 PowerShell PATH 解析測試組（涵蓋 `nm3u8dl` 優先解析至 `.ps1`、含 `,` + `=` + 多組 `&` + `node=` 的 `MOND-002` 複雜 URL、2 步預設互動模式不暫停、`-d`/`-r`/`-a` 無值詢問與帶值覆寫及組合、未知旗標報錯、4 參數/3 參數/空 `""` 佔位、`D:\` 與 `D:\My Videos\`、`/?`/`-h`/`--help`、缺必填參數、找不到執行檔與 exit code 傳遞），並執行測試確認全部通過。
- [x] 1.3 更新 `README.md`，將日常建議流程調整為 2 步互動模式與 `-d`/`-r`/`-a` 旗標範例（含開詢問與直接帶值），同時保留單行位置參數模式說明，並補充 PowerShell/CMD 雙入口解析與 `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` 注意事項，核對文件中所有範例與實際行為一致。

## 2. 更新 `nm3u8dl.bat`（原始引數解析、2 步互動與可選旗標）與回歸測試

- [x] 2.1 修改 `nm3u8dl.bat`，改以空白/Tab 與雙引號配對解析 `%*`（保留未加引號的 `=`、`,`、`;` 以及空引號 `""`、`!`、`&`、`%20`），並同步實作與 `nm3u8dl.ps1` 完全一致的 2 步預設互動模式（移除 `pause`）與 `-d`/`--dir`/`--save-dir`、`-r`/`--referer`、`-a`/`--all` 旗標解析及未知旗標報錯，確認維持 UTF-8 無 BOM 與 CRLF 格式。
- [x] 2.2 更新與擴充 `tests/test_nm3u8dl.ps1` 中的 `nm3u8dl.bat` 測試組：調整既有互動測試對齊 2 步預設互動（無 `pause`），新增 `-d`/`-r`/`-a`（無值與帶值及組合）、未知旗標報錯，以及未加引號含 `=`、`,`、`;` 與 `%20` 的 URL 回歸測試，執行測試確認全部通過。

## 3. 整合驗證

- [x] 3.1 執行完整驗證腳本 `powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_nm3u8dl.ps1`，確認所有 `nm3u8dl.bat` 與 `nm3u8dl.ps1` 測試 100% 通過，並以 PowerShell 實測「互動模式（2 步）」與「單行模式（`nm3u8dl "<url>" "<name>"`）」帶入使用者回報的 `MOND-002` 與 `START-690` 兩個完整網址，確認 mock `N_m3u8DL-RE.exe` 收到的引數完全無截斷。
