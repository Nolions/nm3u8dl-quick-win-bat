@echo off
setlocal EnableExtensions DisableDelayedExpansion
chcp 65001 >nul <nul

set "SCRIPT_DIR=%~dp0"
set "SCRIPT_NAME=%~nx0"
set "RAW="
set RAW=%*

setlocal EnableDelayedExpansion

set "DEFAULT_SAVE_DIR=D:\"
set "DEFAULT_REFERER=https://fc2stream.tv/"
set "EXIT_CODE=0"

set "TOK_COUNT=0"
set "IN_QUOTE=0"
set "IN_TOK=0"
set "CUR="
set "TAB=	"

:tok_loop
if not defined RAW goto :tok_done
set "CH=!RAW:~0,1!"
set "RAW=!RAW:~1!"
set "TEST=!CH:"=!"
if not defined TEST (
    set "IN_TOK=1"
    if "!IN_QUOTE!"=="0" (
        set "IN_QUOTE=1"
    ) else (
        set "IN_QUOTE=0"
    )
    goto :tok_loop
)
if "!IN_QUOTE!"=="0" (
    if "!CH!"==" " (
        if "!IN_TOK!"=="1" (
            set /a TOK_COUNT+=1
            set "TOK_!TOK_COUNT!=!CUR!"
            set "CUR="
            set "IN_TOK=0"
        )
        goto :tok_loop
    )
    if "!CH!"=="!TAB!" (
        if "!IN_TOK!"=="1" (
            set /a TOK_COUNT+=1
            set "TOK_!TOK_COUNT!=!CUR!"
            set "CUR="
            set "IN_TOK=0"
        )
        goto :tok_loop
    )
)
set "IN_TOK=1"
set "CUR=!CUR!!CH!"
goto :tok_loop

:tok_done
if "!IN_TOK!"=="1" (
    set /a TOK_COUNT+=1
    set "TOK_!TOK_COUNT!=!CUR!"
)
set "CUR="
set "CH="
set "TEST="

set "PROMPT_DIR=0"
set "PROMPT_REFERER=0"
set "FLAG_SAVE_DIR="
set "FLAG_REFERER="
set "POS_COUNT=0"
set "IDX=1"

:parse_loop
if !IDX! gtr !TOK_COUNT! goto :parse_done
for %%k in (!IDX!) do set "TOK=!TOK_%%k!"

if "!TOK!"=="/?" goto :show_help
if /i "!TOK!"=="-h" goto :show_help
if /i "!TOK!"=="--help" goto :show_help

if /i "!TOK!"=="-d" goto :flag_dir
if /i "!TOK!"=="--dir" goto :flag_dir
if /i "!TOK!"=="--save-dir" goto :flag_dir

if /i "!TOK!"=="-r" goto :flag_referer
if /i "!TOK!"=="--referer" goto :flag_referer

if /i "!TOK!"=="-a" goto :flag_all
if /i "!TOK!"=="--all" goto :flag_all

if defined TOK (
    if "!TOK:~0,1!"=="-" (
        echo [ERROR] 不支援的選項：!TOK!
        echo.
        set "EXIT_CODE=1"
        goto :show_usage_and_exit
    )
)

set /a POS_COUNT+=1
set "POS_!POS_COUNT!=!TOK!"
set /a IDX+=1
goto :parse_loop

:flag_dir
set /a NEXT_IDX=IDX+1
if !NEXT_IDX! leq !TOK_COUNT! (
    for %%k in (!NEXT_IDX!) do set "NEXT_TOK=!TOK_%%k!"
    set "NEXT_IS_FLAG=0"
    if defined NEXT_TOK (
        if "!NEXT_TOK!"=="/?" set "NEXT_IS_FLAG=1"
        if "!NEXT_TOK:~0,1!"=="-" set "NEXT_IS_FLAG=1"
    )
    if "!NEXT_IS_FLAG!"=="0" (
        set "FLAG_SAVE_DIR=!NEXT_TOK!"
        if not defined FLAG_SAVE_DIR set "PROMPT_DIR=1"
        set /a IDX+=2
        goto :parse_loop
    )
)
set "PROMPT_DIR=1"
set /a IDX+=1
goto :parse_loop

:flag_referer
set /a NEXT_IDX=IDX+1
if !NEXT_IDX! leq !TOK_COUNT! (
    for %%k in (!NEXT_IDX!) do set "NEXT_TOK=!TOK_%%k!"
    set "NEXT_IS_FLAG=0"
    if defined NEXT_TOK (
        if "!NEXT_TOK!"=="/?" set "NEXT_IS_FLAG=1"
        if "!NEXT_TOK:~0,1!"=="-" set "NEXT_IS_FLAG=1"
    )
    if "!NEXT_IS_FLAG!"=="0" (
        set "FLAG_REFERER=!NEXT_TOK!"
        if not defined FLAG_REFERER set "PROMPT_REFERER=1"
        set /a IDX+=2
        goto :parse_loop
    )
)
set "PROMPT_REFERER=1"
set /a IDX+=1
goto :parse_loop

:flag_all
set "PROMPT_DIR=1"
set "PROMPT_REFERER=1"
set /a IDX+=1
goto :parse_loop

:parse_done
set "URL="
set "SAVE_NAME="
set "SAVE_DIR="
set "REFERER="

if "!POS_COUNT!"=="0" goto :interactive_mode

set "URL=!POS_1!"
set "SAVE_NAME=!POS_2!"
set "POS_SAVE_DIR=!POS_3!"
set "POS_REFERER=!POS_4!"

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

if defined FLAG_SAVE_DIR (
    set "SAVE_DIR=!FLAG_SAVE_DIR!"
) else if defined POS_SAVE_DIR (
    set "SAVE_DIR=!POS_SAVE_DIR!"
) else if "!PROMPT_DIR!"=="1" (
    set /p "SAVE_DIR=請輸入儲存目錄（選填，按 Enter 使用預設 !DEFAULT_SAVE_DIR!）: "
    if defined SAVE_DIR set "SAVE_DIR=!SAVE_DIR:"=!"
)

if defined FLAG_REFERER (
    set "REFERER=!FLAG_REFERER!"
) else if defined POS_REFERER (
    set "REFERER=!POS_REFERER!"
) else if "!PROMPT_REFERER!"=="1" (
    set /p "REFERER=請輸入 Referer 網址（選填，按 Enter 使用預設 !DEFAULT_REFERER!）: "
    if defined REFERER set "REFERER=!REFERER:"=!"
)

goto :apply_defaults

:interactive_mode
echo === N_m3u8DL-RE 下載工具（互動模式） ===
echo.
set /p "URL=請輸入 m3u8 串流網址（必填）: "
if defined URL set "URL=!URL:"=!"
if not defined URL (
    echo [ERROR] 串流網址為必填欄位，已取消執行。
    set "EXIT_CODE=1"
    goto :finish
)

set /p "SAVE_NAME=請輸入輸出檔名（必填）: "
if defined SAVE_NAME set "SAVE_NAME=!SAVE_NAME:"=!"
if not defined SAVE_NAME (
    echo [ERROR] 輸出檔名為必填欄位，已取消執行。
    set "EXIT_CODE=1"
    goto :finish
)

if defined FLAG_SAVE_DIR (
    set "SAVE_DIR=!FLAG_SAVE_DIR!"
) else if "!PROMPT_DIR!"=="1" (
    set /p "SAVE_DIR=請輸入儲存目錄（選填，按 Enter 使用預設 !DEFAULT_SAVE_DIR!）: "
    if defined SAVE_DIR set "SAVE_DIR=!SAVE_DIR:"=!"
)

if defined FLAG_REFERER (
    set "REFERER=!FLAG_REFERER!"
) else if "!PROMPT_REFERER!"=="1" (
    set /p "REFERER=請輸入 Referer 網址（選填，按 Enter 使用預設 !DEFAULT_REFERER!）: "
    if defined REFERER set "REFERER=!REFERER:"=!"
)
echo.
goto :apply_defaults

:apply_defaults
if not defined SAVE_DIR set "SAVE_DIR=!DEFAULT_SAVE_DIR!"
if not defined REFERER set "REFERER=!DEFAULT_REFERER!"

set "NM3U8DL_EXE="
if exist "!SCRIPT_DIR!N_m3u8DL-RE.exe" set "NM3U8DL_EXE=!SCRIPT_DIR!N_m3u8DL-RE.exe"
if not defined NM3U8DL_EXE (
    where N_m3u8DL-RE >nul 2>&1
    if not errorlevel 1 set "NM3U8DL_EXE=N_m3u8DL-RE"
)

if not defined NM3U8DL_EXE (
    echo [ERROR] 找不到 N_m3u8DL-RE 執行檔。請將 N_m3u8DL-RE.exe 放在此腳本同目錄，或加入系統 PATH。
    set "EXIT_CODE=1"
    goto :finish
)

set "SAVE_DIR_ARG=!SAVE_DIR!"
set "_TAIL=!SAVE_DIR!"
:escape_dir_loop
if not defined _TAIL goto :escape_dir_done
if not "!_TAIL:~-1!"=="\" goto :escape_dir_done
set "SAVE_DIR_ARG=!SAVE_DIR_ARG!\"
set "_TAIL=!_TAIL:~0,-1!"
goto :escape_dir_loop
:escape_dir_done
set "_TAIL="

"!NM3U8DL_EXE!" "!URL!" --save-dir "!SAVE_DIR_ARG!" --save-name "!SAVE_NAME!" --header "Referer: !REFERER!" --del-after-done
set "EXIT_CODE=!ERRORLEVEL!"
goto :finish

:show_help
set "EXIT_CODE=0"
:show_usage_and_exit
echo 用法:
echo   !SCRIPT_NAME! [選項]                                         （互動輸入模式，預設僅詢問網址與檔名）
echo   !SCRIPT_NAME! "^<url^>" "^<save-name^>" ["^<save-dir^>"] ["^<referer^>"] [選項]
echo   !SCRIPT_NAME! /? ^| -h ^| --help                               （顯示此說明）
echo.
echo 選項（可自由組合，後方不接值則開啟互動詢問，接值則直接套用）:
echo   -d, --dir, --save-dir [^<路徑^>]  詢問或指定儲存目錄（預設: !DEFAULT_SAVE_DIR!）
echo   -r, --referer [^<網址^>]          詢問或指定 Referer 網址（預設: !DEFAULT_REFERER!）
echo   -a, --all                       同時詢問儲存目錄與 Referer（等同 -d -r）
echo.
echo 位置參數:
echo   ^<url^>         （必填）m3u8 串流網址（CMD 單行模式若含 ^& 字元請加上雙引號）
echo   ^<save-name^>   （必填）輸出檔名（對應 --save-name）
echo   ^<save-dir^>    （選填）儲存目錄（對應 --save-dir，預設: !DEFAULT_SAVE_DIR!）
echo   ^<referer^>     （選填）Referer 網址（自動組裝 --header "Referer: ^<referer^>"，預設: !DEFAULT_REFERER!）
echo.
echo 範例:
echo   !SCRIPT_NAME!
echo   !SCRIPT_NAME! -d
echo   !SCRIPT_NAME! -d "E:\Videos" -r
echo   !SCRIPT_NAME! -a
echo   !SCRIPT_NAME! "https://fc2stream.tv/stream/master.m3u8" "tldc-069"
echo   !SCRIPT_NAME! "https://example.com/master.m3u8" "clip-03" -r "https://custom.site/"
exit /b !EXIT_CODE!

:finish
exit /b !EXIT_CODE!
