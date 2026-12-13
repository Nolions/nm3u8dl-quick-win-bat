@echo off
setlocal EnableExtensions DisableDelayedExpansion
chcp 65001 >nul <nul

set "DEFAULT_SAVE_DIR=D:\"
set "DEFAULT_REFERER=https://fc2stream.tv/"
set "INTERACTIVE=0"
set "EXIT_CODE=0"

set "URL=%~1"
set "SAVE_NAME=%~2"
set "SAVE_DIR=%~3"
set "REFERER=%~4"

if "%URL%"=="/?" goto :show_help
if /i "%URL%"=="-h" goto :show_help
if /i "%URL%"=="--help" goto :show_help

if not defined URL if not defined SAVE_NAME if not defined SAVE_DIR if not defined REFERER goto :interactive_mode

if not defined URL (
    echo [ERROR] 缺少必填參數：串流網址 ^(^<url^>^)。
    echo.
    set "EXIT_CODE=1"
    goto :show_usage_and_exit
)

if not defined SAVE_NAME (
    echo [ERROR] 缺少必填參數：輸出檔名 ^(^<save-name^>^)。
    echo.
    set "EXIT_CODE=1"
    goto :show_usage_and_exit
)

goto :apply_defaults

:interactive_mode
set "INTERACTIVE=1"
echo === N_m3u8DL-RE 下載工具（互動模式） ===
echo.
set /p "URL=請輸入 m3u8 串流網址（必填）: "
if defined URL set "URL=%URL:"=%"
if not defined URL (
    echo [ERROR] 串流網址為必填欄位，已取消執行。
    set "EXIT_CODE=1"
    goto :finish
)

set /p "SAVE_NAME=請輸入輸出檔名（必填）: "
if defined SAVE_NAME set "SAVE_NAME=%SAVE_NAME:"=%"
if not defined SAVE_NAME (
    echo [ERROR] 輸出檔名為必填欄位，已取消執行。
    set "EXIT_CODE=1"
    goto :finish
)

set /p "SAVE_DIR=請輸入儲存目錄（選填，按 Enter 使用預設 %DEFAULT_SAVE_DIR%）: "
if defined SAVE_DIR set "SAVE_DIR=%SAVE_DIR:"=%"

set /p "REFERER=請輸入 Referer 網址（選填，按 Enter 使用預設 %DEFAULT_REFERER%）: "
if defined REFERER set "REFERER=%REFERER:"=%"
echo.
goto :apply_defaults

:apply_defaults
if not defined SAVE_DIR set "SAVE_DIR=%DEFAULT_SAVE_DIR%"
if not defined REFERER set "REFERER=%DEFAULT_REFERER%"

set "NM3U8DL_EXE="
if exist "%~dp0N_m3u8DL-RE.exe" set "NM3U8DL_EXE=%~dp0N_m3u8DL-RE.exe"
if not defined NM3U8DL_EXE (
    where N_m3u8DL-RE >nul 2>&1
    if not errorlevel 1 set "NM3U8DL_EXE=N_m3u8DL-RE"
)

if not defined NM3U8DL_EXE (
    echo [ERROR] 找不到 N_m3u8DL-RE 執行檔。請將 N_m3u8DL-RE.exe 放在此腳本同目錄，或加入系統 PATH。
    set "EXIT_CODE=1"
    goto :finish
)

set "SAVE_DIR_ARG=%SAVE_DIR%"
set "_TAIL=%SAVE_DIR%"
:escape_dir_loop
if not defined _TAIL goto :escape_dir_done
if not "%_TAIL:~-1%"=="\" goto :escape_dir_done
set "SAVE_DIR_ARG=%SAVE_DIR_ARG%\"
set "_TAIL=%_TAIL:~0,-1%"
goto :escape_dir_loop
:escape_dir_done
set "_TAIL="

"%NM3U8DL_EXE%" "%URL%" --save-dir "%SAVE_DIR_ARG%" --save-name "%SAVE_NAME%" --header "Referer: %REFERER%" --del-after-done
set "EXIT_CODE=%ERRORLEVEL%"
goto :finish

:show_help
set "EXIT_CODE=0"
:show_usage_and_exit
echo 用法:
echo   %~nx0 "<url>" "<save-name>" ["<save-dir>"] ["<referer>"]
echo   %~nx0                         （不帶參數直接執行將進入互動輸入模式）
echo   %~nx0 /? ^| -h ^| --help        （顯示此說明）
echo.
echo 參數說明:
echo   ^<url^>         （必填）m3u8 串流網址（若含 ^& 字元請務必加上雙引號）
echo   ^<save-name^>   （必填）輸出檔名（對應 --save-name）
echo   ^<save-dir^>    （選填）儲存目錄（對應 --save-dir，預設: %DEFAULT_SAVE_DIR%）
echo   ^<referer^>     （選填）Referer 網址（自動組裝 --header "Referer: <referer>"，預設: %DEFAULT_REFERER%）
echo.
echo 範例:
echo   %~nx0 "https://fc2stream.tv/stream/master.m3u8" "tldc-069"
echo   %~nx0 "https://example.com/live/master.m3u8" "clip-01" "E:\Downloads" "https://example.com/"
echo   %~nx0 "https://example.com/master.m3u8" "clip-03" "" "https://custom.site/"
exit /b %EXIT_CODE%

:finish
if "%INTERACTIVE%"=="1" pause
exit /b %EXIT_CODE%
