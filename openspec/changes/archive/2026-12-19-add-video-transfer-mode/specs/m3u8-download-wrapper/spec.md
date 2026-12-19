# Spec Delta

## ADDED Requirements

### Requirement: 轉檔模式與下載旗標互斥
`nm3u8dl.bat` SHALL 拒絕同時指定 `-t`／`--transfer` 與下載專用提示旗標（`-d`、`--dir`、`--save-dir`、`-r`、`--referer`、`-a`、`--all`），印出明確錯誤訊息與使用說明，不呼叫 `N_m3u8DL-RE` 或 `ffmpeg`，並以非零退出碼結束且不暫停。

#### Scenario: 混用轉檔旗標與下載提示旗標時拒絕執行
- **WHEN** 使用者執行 `nm3u8dl.bat -t -d`、`nm3u8dl.bat -r --transfer` 或 `nm3u8dl.bat -a -t`
- **THEN** 腳本印出 `-t`/`--transfer` 不可與下載提示旗標同時使用的錯誤訊息並顯示使用說明，不呼叫 `N_m3u8DL-RE` 或 `ffmpeg`，不暫停，並以非零退出碼結束

## MODIFIED Requirements

### Requirement: Command-line help and non-flag argument rejection
當以說明旗標（`/?`、`-h` 或 `--help`）執行時，`nm3u8dl.bat` SHALL 顯示純互動使用說明而不呼叫 `N_m3u8DL-RE` 並以退出碼 0 結束；當傳入任何非旗標參數（例如位置網址、輸出檔名或接在 `-d`/`-r` 後方的數值）時，`nm3u8dl.bat` SHALL 拒絕執行並顯示引導至互動模式的錯誤訊息與使用說明，不呼叫 `N_m3u8DL-RE`，並以非零退出碼結束且不暫停。

#### Scenario: Help flag displays usage and exits cleanly
- **WHEN** 使用者執行 `nm3u8dl.bat --help`（或 `/?`、`-h`）
- **THEN** 腳本僅印出純互動用法、支援旗標（`-d`/`--dir`/`--save-dir`、`-r`/`--referer`、`-a`/`--all`、`-t`/`--transfer`、`-v`/`--version`）、預設值與純旗標範例（不含 `<url>`、`<save-name>`、`-d "E:\Videos"` 或 `-r "https://..."` 等位置或帶值語法），不呼叫 `N_m3u8DL-RE`，不暫停，並以退出碼 0 結束

#### Scenario: Positional or flag-value argument is rejected
- **WHEN** 使用者執行 `nm3u8dl.bat "https://fc2stream.tv/stream/master.m3u8"`、`nm3u8dl.bat -d "E:\Videos"` 或 `nm3u8dl.bat -r "https://custom.site/"`
- **THEN** 腳本印出不支援命令列直接傳入數值／位置參數並引導改用互動模式的錯誤訊息與使用說明，不呼叫 `N_m3u8DL-RE`，不暫停，並以非零退出碼結束
