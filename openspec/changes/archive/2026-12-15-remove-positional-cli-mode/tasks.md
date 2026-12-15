# Tasks

## 1. 移除 `nm3u8dl.ps1` 並簡化 `nm3u8dl.bat` 為純互動＋純開關旗標模式

- [x] 1.1 刪除根目錄 `nm3u8dl.ps1`，確認專案僅保留單一入口 `nm3u8dl.bat`。
- [x] 1.2 修改 `nm3u8dl.bat`，移除位置參數模式以及 `-d`/`-r` 後方直接帶值邏輯，讓 `-d`/`--dir`/`--save-dir`、`-r`/`--referer`、`-a`/`--all` 僅作為開啟互動詢問的純布林開關；遇到任何非旗標引數（含網址、檔名或 `-d`/`-r` 後接值、空字串 `""`）皆印出明確錯誤與精簡互動說明並以 exit code 1 退出；清理 `--help`/`-h`/`/?` 輸出移除所有位置參數與帶值範例，保留 2 步預設互動模式（無 `pause`）與尾端反斜線跳脫，並驗證檔案維持 UTF-8 無 BOM 與 CRLF 格式。

## 2. 更新測試套件與文件

- [x] 2.1 更新 `tests/test_nm3u8dl.ps1`，移除 `nm3u8dl.ps1`、舊位置參數與旗標帶值成功測試，新增位置參數與旗標帶值（`-d "E:\Videos"`、`-r "https://custom.site/"`）被拒測試、`--help`/`-h`/`/?` 輸出不含任何帶值或位置參數範例的斷言、PowerShell 透過 PATH 呼叫 `nm3u8dl` 互動輸入 `MOND-002` 與 `START-690` 完整 URL 測試與 `-d`/`-r`/`-d -r`/`-a` 互動測試，執行測試確認全部通過。
- [x] 2.2 更新 `README.md`，移除單行位置參數、旗標直接帶值（如 `-d "E:\Videos"`、`-r "https://custom.site/"`）與 `nm3u8dl.ps1` / ExecutionPolicy 段落，聚焦於單一 `nm3u8dl.bat` 純互動＋純開關旗標用法，並核對文件範例與實際腳本輸出一致。

## 3. 整合驗證

- [x] 3.1 執行完整驗證腳本 `powershell -NoProfile -ExecutionPolicy Bypass -File tests\test_nm3u8dl.ps1` 確認 100% 通過，並驗證在 PowerShell 中執行 `nm3u8dl` 直接解析至 `nm3u8dl.bat`、`nm3u8dl --help` 僅顯示純開關範例，且 `nm3u8dl "https://example.com/a.m3u8"` 與 `nm3u8dl -r "https://custom.site/"` 皆回傳非零錯誤碼與指引訊息。
