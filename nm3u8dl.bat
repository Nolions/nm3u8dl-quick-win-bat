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
set "TRANSFER_MODE=0"
set "IDX=1"

:parse_loop
if !IDX! gtr !TOK_COUNT! goto :parse_done
for %%k in (!IDX!) do set "TOK=!TOK_%%k!"

if "!TOK!"=="/?" goto :show_help
if /i "!TOK!"=="-h" goto :show_help
if /i "!TOK!"=="--help" goto :show_help

if /i "!TOK!"=="-v" goto :show_version
if /i "!TOK!"=="--version" goto :show_version

if /i "!TOK!"=="-d" goto :flag_dir
if /i "!TOK!"=="--dir" goto :flag_dir
if /i "!TOK!"=="--save-dir" goto :flag_dir

if /i "!TOK!"=="-r" goto :flag_referer
if /i "!TOK!"=="--referer" goto :flag_referer

if /i "!TOK!"=="-a" goto :flag_all
if /i "!TOK!"=="--all" goto :flag_all

if /i "!TOK!"=="-t" goto :flag_transfer
if /i "!TOK!"=="--transfer" goto :flag_transfer

if defined TOK (
    if "!TOK:~0,1!"=="-" (
        echo [ERROR] 不支援的選項：!TOK!
        echo.
        set "EXIT_CODE=1"
        goto :show_usage_and_exit
    )
)

echo [ERROR] 不支援從命令列直接傳入數值或位置參數。請直接執行 !SCRIPT_NAME!（可加 -d / -r / -a）由互動提示輸入。
echo.
set "EXIT_CODE=1"
goto :show_usage_and_exit

:flag_dir
set "PROMPT_DIR=1"
set /a IDX+=1
goto :parse_loop

:flag_referer
set "PROMPT_REFERER=1"
set /a IDX+=1
goto :parse_loop

:flag_all
set "PROMPT_DIR=1"
set "PROMPT_REFERER=1"
set /a IDX+=1
goto :parse_loop

:flag_transfer
set "TRANSFER_MODE=1"
set /a IDX+=1
goto :parse_loop

:parse_done
if "!TRANSFER_MODE!"=="1" (
    if "!PROMPT_DIR!"=="1" goto :err_transfer_conflict
    if "!PROMPT_REFERER!"=="1" goto :err_transfer_conflict
    goto :transfer_mode
)
goto :interactive_mode

:err_transfer_conflict
echo [ERROR] -t / --transfer 轉檔模式不可與 -d / -r / -a 下載提示選項同時使用。
echo.
set "EXIT_CODE=1"
goto :show_usage_and_exit

:transfer_mode
set "INPUT_FILE="
echo === ffmpeg 影片轉檔模式（互動模式） ===
echo.
set /p "INPUT_FILE=請輸入要轉檔的影片檔案路徑（必填）: "
if defined INPUT_FILE set "INPUT_FILE=!INPUT_FILE:"=!"
if not defined INPUT_FILE (
    echo [ERROR] 影片檔案路徑為必填欄位，已取消執行。
    set "EXIT_CODE=1"
    goto :finish
)

if not exist "!INPUT_FILE!" (
    echo [ERROR] 找不到檔案：!INPUT_FILE!
    set "EXIT_CODE=1"
    goto :finish
)

if exist "!INPUT_FILE!\NUL" (
    echo [ERROR] 輸入路徑為資料夾而非檔案：!INPUT_FILE!
    set "EXIT_CODE=1"
    goto :finish
)

set "OUT_DIR="
set "OUT_NAME="
set "OUT_EXT="
set "FILE_ATTR="
for %%F in ("!INPUT_FILE!") do (
    set "OUT_DIR=%%~dpF"
    set "OUT_NAME=%%~nF"
    set "OUT_EXT=%%~xF"
    set "FILE_ATTR=%%~aF"
)
if defined FILE_ATTR (
    if /i "!FILE_ATTR:~0,1!"=="d" (
        echo [ERROR] 輸入路徑為資料夾而非檔案：!INPUT_FILE!
        set "EXIT_CODE=1"
        goto :finish
    )
)

call :resolve_exe ffmpeg FFMPEG_EXE
if not defined FFMPEG_EXE (
    echo [ERROR] 找不到 ffmpeg 執行檔。請將 ffmpeg.exe 放在此腳本同目錄，或加入系統 PATH。
    set "EXIT_CODE=1"
    goto :finish
)

set "SCALE_MODE=fallback"
set "VIDEO_HEIGHT="
call :resolve_exe ffprobe FFPROBE_EXE
if defined FFPROBE_EXE (
    call :probe_video_height "!FFPROBE_EXE!" "!INPUT_FILE!" VIDEO_HEIGHT
)
if defined VIDEO_HEIGHT (
    set "VIDEO_HEIGHT=!VIDEO_HEIGHT: =!"
    set "VIDEO_HEIGHT=!VIDEO_HEIGHT:,=!"
)
if defined VIDEO_HEIGHT (
    set "_NON_DIGIT="
    for /f "delims=0123456789" %%X in ("!VIDEO_HEIGHT!") do set "_NON_DIGIT=1"
    if not defined _NON_DIGIT (
        if !VIDEO_HEIGHT! gtr 720 (
            set "SCALE_MODE=720"
        ) else if !VIDEO_HEIGHT! gtr 0 (
            set "SCALE_MODE=none"
        )
    )
    set "_NON_DIGIT="
)

if /i not "!OUT_EXT!"==".mp4" (
    set "OUTPUT_FILE=!OUT_DIR!!OUT_NAME!.mp4"
) else if "!SCALE_MODE!"=="720" (
    set "OUTPUT_FILE=!OUT_DIR!!OUT_NAME!_720p.mp4"
) else (
    set "OUTPUT_FILE=!OUT_DIR!!OUT_NAME!_converted.mp4"
)

echo.
if "!SCALE_MODE!"=="720" (
    "!FFMPEG_EXE!" -hide_banner -stats -i "!INPUT_FILE!" -preset veryfast -vf "scale=-2:720" -crf 28 -c:a copy "!OUTPUT_FILE!"
) else if "!SCALE_MODE!"=="none" (
    "!FFMPEG_EXE!" -hide_banner -stats -i "!INPUT_FILE!" -preset veryfast -crf 28 -c:a copy "!OUTPUT_FILE!"
) else (
    "!FFMPEG_EXE!" -hide_banner -stats -i "!INPUT_FILE!" -preset veryfast -vf "scale=-2:'min(720,ih)'" -crf 28 -c:a copy "!OUTPUT_FILE!"
)
set "EXIT_CODE=!ERRORLEVEL!"
goto :finish

:interactive_mode
set "URL="
set "SAVE_NAME="
set "SAVE_DIR="
set "REFERER="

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

if "!PROMPT_DIR!"=="1" (
    set /p "SAVE_DIR=請輸入儲存目錄（選填，按 Enter 使用預設 !DEFAULT_SAVE_DIR!）: "
    if defined SAVE_DIR set "SAVE_DIR=!SAVE_DIR:"=!"
)

if "!PROMPT_REFERER!"=="1" (
    set /p "REFERER=請輸入 Referer 網址（選填，按 Enter 使用預設 !DEFAULT_REFERER!）: "
    if defined REFERER set "REFERER=!REFERER:"=!"
)
echo.

:apply_defaults
if not defined SAVE_DIR set "SAVE_DIR=!DEFAULT_SAVE_DIR!"
if not defined REFERER set "REFERER=!DEFAULT_REFERER!"

call :resolve_exe N_m3u8DL-RE NM3U8DL_EXE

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
echo   !SCRIPT_NAME! [選項]                 （互動下載模式，預設僅詢問網址與檔名）
echo   !SCRIPT_NAME! -t ^| --transfer        （互動轉檔模式，以 ffmpeg 轉為 MP4，高度 ^> 720p 自動縮放至 720p）
echo   !SCRIPT_NAME! -v ^| --version         （顯示 N_m3u8DL-RE 與 ffmpeg 版本）
echo   !SCRIPT_NAME! /? ^| -h ^| --help       （顯示此說明）
echo.
echo 選項（純開關，決定要額外詢問哪些選填欄位或切換模式）:
echo   -d, --dir, --save-dir   額外詢問儲存目錄（預設: !DEFAULT_SAVE_DIR!）
echo   -r, --referer           額外詢問 Referer 網址（預設: !DEFAULT_REFERER!）
echo   -a, --all               同時詢問儲存目錄與 Referer（等同 -d -r）
echo   -t, --transfer          進入本機影片轉檔模式（不可與 -d / -r / -a 同時使用）
echo   -v, --version           顯示 N_m3u8DL-RE 與 ffmpeg 版本並退出
echo.
echo 範例:
echo   !SCRIPT_NAME!
echo   !SCRIPT_NAME! -d
echo   !SCRIPT_NAME! -r
echo   !SCRIPT_NAME! -d -r
echo   !SCRIPT_NAME! -a
echo   !SCRIPT_NAME! -t
echo   !SCRIPT_NAME! -v
exit /b !EXIT_CODE!

:show_version
call :resolve_exe N_m3u8DL-RE NM3U8DL_EXE
if not defined NM3U8DL_EXE (
    set "NM3U8DL_VER=未找到"
) else (
    call :read_first_line "!NM3U8DL_EXE!" "--version" NM3U8DL_VER
    if not defined NM3U8DL_VER set "NM3U8DL_VER=無法取得版本"
)

call :resolve_exe ffmpeg FFMPEG_EXE
if not defined FFMPEG_EXE (
    set "FFMPEG_VER=未找到"
) else (
    call :read_first_line "!FFMPEG_EXE!" "-version" FFMPEG_VER
    if not defined FFMPEG_VER set "FFMPEG_VER=無法取得版本"
)

echo N_m3u8DL-RE: !NM3U8DL_VER!
echo ffmpeg: !FFMPEG_VER!
set "EXIT_CODE=0"
goto :finish

:resolve_exe
set "%~2="
if exist "!SCRIPT_DIR!%~1.exe" set "%~2=!SCRIPT_DIR!%~1.exe"
if not defined %~2 (
    where %~1 >nul 2>&1
    if not errorlevel 1 set "%~2=%~1"
)
exit /b 0

:read_first_line
set "%~3="
for /f "delims=" %%L in ('call "%~1" %~2 2^>nul') do (
    if not defined %~3 (
        set "_LINE=%%L"
        if defined _LINE (
            set "_TRIM=!_LINE: =!"
            if defined _TRIM set "%~3=!_LINE!"
        )
    )
)
set "_LINE="
set "_TRIM="
exit /b 0

:probe_video_height
set "%~3="
for /f "delims=" %%L in ('call "%~1" -v error -select_streams v:0 -show_entries "stream=height" -of "csv=p=0" "%~2" 2^>nul') do (
    if not defined %~3 (
        set "_LINE=%%L"
        if defined _LINE (
            set "_TRIM=!_LINE: =!"
            if defined _TRIM set "%~3=!_LINE!"
        )
    )
)
set "_LINE="
set "_TRIM="
exit /b 0

:finish
exit /b !EXIT_CODE!
