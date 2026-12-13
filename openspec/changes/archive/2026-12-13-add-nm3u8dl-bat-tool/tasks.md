# Tasks

## 1. CLI Parameter Wrapper & Safe Quoting

- [x] 1.1 建立 `nm3u8dl.bat`（UTF-8 無 BOM、CRLF），實作說明旗標（`/?`、`-h`、`--help`）、4 個位置參數解析（`<url>`、`<save-name>`、`[save-dir]`、`[referer]`）、預設值套用（`D:\` 與 `https://fc2stream.tv/`）、`--header "Referer: <referer>"` 組裝、`--del-after-done` 傳遞、尾端反斜線加倍跳脫、`N_m3u8DL-RE` 執行檔查找與 exit code 傳遞；建立自動化驗證腳本 `tests\test_nm3u8dl.ps1`（使用臨時編譯的 .NET mock `N_m3u8DL-RE.exe` 置於 `PATH` 前方），執行並驗證所有 CLI 情境（僅 2 參數、4 參數全帶、僅覆寫路徑、空字串路徑佔位+自訂 Referer、`D:\` 與含空白路徑、含 `?`/`&`/`=`/`!` 網址、說明旗標、缺必填參數報錯、成功與失敗 exit code 傳遞）全部通過。
- [x] 1.2 於 `tests\test_nm3u8dl.ps1` 驗證當 `N_m3u8DL-RE` 不存在於腳本目錄與 `PATH` 時，`nm3u8dl.bat` 會輸出清楚錯誤訊息並回傳非零 exit code。

## 2. Interactive Prompt Mode & Usage Documentation

- [x] 2.1 在 `nm3u8dl.bat` 實作無參數時的互動輸入模式（提示必填的 URL 與檔名、顯示預設值的選填儲存目錄與 Referer、清除貼上時可能帶入的外層雙引號、空白必填輸入時中止且不執行 `N_m3u8DL-RE`、結束前執行 `pause`）；於 `tests\test_nm3u8dl.ps1` 透過重新導向 stdin 驗證「按 Enter 套用預設值」、「輸入自訂值」與「留空必填欄位報錯」三項互動情境全部通過。
- [x] 2.2 建立 `README.md`，說明 `nm3u8dl.bat` 的位置參數順序、預設值、雙擊互動模式、含 `&` 網址的引號注意事項與常見指令範例；以 `nm3u8dl.bat --help` 及 mock 執行驗證文件中記載的指令格式與實際輸出一致。
