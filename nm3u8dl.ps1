$defaultSaveDir = 'D:\'
$defaultReferer = 'https://fc2stream.tv/'

function Show-Usage {
    $cmdName = [System.IO.Path]::GetFileNameWithoutExtension($PSCommandPath)
    Write-Output '用法:'
    Write-Output "  $cmdName [選項]                                         （互動輸入模式，預設僅詢問網址與檔名）"
    Write-Output "  $cmdName `"<url>`" `"<save-name>`" [`"<save-dir>`"] [`"<referer>`"] [選項]"
    Write-Output "  $cmdName /? | -h | --help                               （顯示此說明）"
    Write-Output ''
    Write-Output '選項（可自由組合，後方不接值則開啟互動詢問，接值則直接套用）:'
    Write-Output "  -d, --dir, --save-dir [<路徑>]  詢問或指定儲存目錄（預設: $defaultSaveDir）"
    Write-Output "  -r, --referer [<網址>]          詢問或指定 Referer 網址（預設: $defaultReferer）"
    Write-Output '  -a, --all                       同時詢問儲存目錄與 Referer（等同 -d -r）'
    Write-Output ''
    Write-Output '位置參數:'
    Write-Output '  <url>         （必填）m3u8 串流網址'
    Write-Output '  <save-name>   （必填）輸出檔名（對應 --save-name）'
    Write-Output "  <save-dir>    （選填）儲存目錄（對應 --save-dir，預設: $defaultSaveDir）"
    Write-Output "  <referer>     （選填）Referer 網址（自動組裝 --header `"Referer: <referer>`"，預設: $defaultReferer）"
    Write-Output ''
    Write-Output '範例:'
    Write-Output "  $cmdName"
    Write-Output "  $cmdName -d"
    Write-Output "  $cmdName -d `"E:\Videos`" -r"
    Write-Output "  $cmdName -a"
    Write-Output "  $cmdName `"https://example.com/live/master.m3u8?t=1&s=2`" `"clip-01`""
    Write-Output "  $cmdName `"https://example.com/live/master.m3u8`" `"clip-01`" -r `"https://custom.site/`""
}

function Test-IsFlag {
    param([string]$Token)
    if ([string]::IsNullOrEmpty($Token)) {
        return $false
    }
    return ($Token -eq '/?') -or $Token.StartsWith('-')
}

function Read-PromptValue {
    param([string]$Label)
    if ([Console]::IsInputRedirected) {
        [Console]::Out.Write("${Label}: ")
        $raw = [Console]::In.ReadLine()
        if ($null -eq $raw) {
            return ''
        }
        return $raw.Replace('"', '')
    }
    $raw = Read-Host -Prompt $Label
    if ($null -eq $raw) {
        return ''
    }
    return $raw.Replace('"', '')
}

$promptDir = $false
$promptReferer = $false
$flagSaveDir = ''
$flagReferer = ''
$posArgs = New-Object System.Collections.Generic.List[string]

$i = 0
while ($i -lt $args.Count) {
    $tok = [string]$args[$i]
    $lower = $tok.ToLowerInvariant()

    if ($lower -eq '/?' -or $lower -eq '-h' -or $lower -eq '--help') {
        Show-Usage
        exit 0
    } elseif ($lower -eq '-d' -or $lower -eq '--dir' -or $lower -eq '--save-dir') {
        if (($i + 1) -lt $args.Count -and -not (Test-IsFlag ([string]$args[$i + 1]))) {
            $flagSaveDir = [string]$args[$i + 1]
            $i++
            if ([string]::IsNullOrEmpty($flagSaveDir)) {
                $promptDir = $true
            }
        } else {
            $promptDir = $true
        }
    } elseif ($lower -eq '-r' -or $lower -eq '--referer') {
        if (($i + 1) -lt $args.Count -and -not (Test-IsFlag ([string]$args[$i + 1]))) {
            $flagReferer = [string]$args[$i + 1]
            $i++
            if ([string]::IsNullOrEmpty($flagReferer)) {
                $promptReferer = $true
            }
        } else {
            $promptReferer = $true
        }
    } elseif ($lower -eq '-a' -or $lower -eq '--all') {
        $promptDir = $true
        $promptReferer = $true
    } elseif (Test-IsFlag $tok) {
        Write-Output "[ERROR] 不支援的選項：$tok"
        Write-Output ''
        Show-Usage
        exit 1
    } else {
        $posArgs.Add($tok)
    }

    $i++
}

$url = ''
$saveName = ''
$saveDir = ''
$referer = ''

if ($posArgs.Count -eq 0) {
    Write-Output '=== N_m3u8DL-RE 下載工具（互動模式） ==='
    Write-Output ''

    $url = Read-PromptValue '請輸入 m3u8 串流網址（必填）'
    if ([string]::IsNullOrEmpty($url)) {
        Write-Output '[ERROR] 串流網址為必填欄位，已取消執行。'
        exit 1
    }

    $saveName = Read-PromptValue '請輸入輸出檔名（必填）'
    if ([string]::IsNullOrEmpty($saveName)) {
        Write-Output '[ERROR] 輸出檔名為必填欄位，已取消執行。'
        exit 1
    }

    if (-not [string]::IsNullOrEmpty($flagSaveDir)) {
        $saveDir = $flagSaveDir
    } elseif ($promptDir) {
        $saveDir = Read-PromptValue "請輸入儲存目錄（選填，按 Enter 使用預設 $defaultSaveDir）"
    }

    if (-not [string]::IsNullOrEmpty($flagReferer)) {
        $referer = $flagReferer
    } elseif ($promptReferer) {
        $referer = Read-PromptValue "請輸入 Referer 網址（選填，按 Enter 使用預設 $defaultReferer）"
    }
    Write-Output ''
} else {
    $url = $posArgs[0]
    if ($posArgs.Count -ge 2) { $saveName = $posArgs[1] }
    $posSaveDir = if ($posArgs.Count -ge 3) { $posArgs[2] } else { '' }
    $posReferer = if ($posArgs.Count -ge 4) { $posArgs[3] } else { '' }

    if ([string]::IsNullOrEmpty($url)) {
        Write-Output '[ERROR] 缺少必填參數：串流網址 (<url>)。'
        Write-Output ''
        Show-Usage
        exit 1
    }

    if ([string]::IsNullOrEmpty($saveName)) {
        Write-Output '[ERROR] 缺少必填參數：輸出檔名 (<save-name>)。'
        Write-Output ''
        Show-Usage
        exit 1
    }

    if (-not [string]::IsNullOrEmpty($flagSaveDir)) {
        $saveDir = $flagSaveDir
    } elseif (-not [string]::IsNullOrEmpty($posSaveDir)) {
        $saveDir = $posSaveDir
    } elseif ($promptDir) {
        $saveDir = Read-PromptValue "請輸入儲存目錄（選填，按 Enter 使用預設 $defaultSaveDir）"
    }

    if (-not [string]::IsNullOrEmpty($flagReferer)) {
        $referer = $flagReferer
    } elseif (-not [string]::IsNullOrEmpty($posReferer)) {
        $referer = $posReferer
    } elseif ($promptReferer) {
        $referer = Read-PromptValue "請輸入 Referer 網址（選填，按 Enter 使用預設 $defaultReferer）"
    }
}

if ([string]::IsNullOrEmpty($saveDir)) {
    $saveDir = $defaultSaveDir
}
if ([string]::IsNullOrEmpty($referer)) {
    $referer = $defaultReferer
}

$nm3u8dlExe = $null
$localExe = Join-Path $PSScriptRoot 'N_m3u8DL-RE.exe'
if (Test-Path -LiteralPath $localExe -PathType Leaf) {
    $nm3u8dlExe = $localExe
} else {
    $cmdInfo = Get-Command 'N_m3u8DL-RE' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmdInfo) {
        $nm3u8dlExe = $cmdInfo.Source
    }
}

if ([string]::IsNullOrEmpty($nm3u8dlExe)) {
    Write-Output '[ERROR] 找不到 N_m3u8DL-RE 執行檔。請將 N_m3u8DL-RE.exe 放在此腳本同目錄，或加入系統 PATH。'
    exit 1
}

$nativePassingVar = Get-Variable -Name PSNativeCommandArgumentPassing -ErrorAction SilentlyContinue
$isLegacyPassing = ($PSVersionTable.PSVersion.Major -lt 7) -or ($null -ne $nativePassingVar -and $nativePassingVar.Value -eq 'Legacy')

$saveDirArg = $saveDir
if ($isLegacyPassing -and ($saveDir -match '\s') -and $saveDir.EndsWith('\')) {
    $saveDirArg = [regex]::Replace($saveDir, '(\\+)$', '$1$1')
}

& $nm3u8dlExe $url '--save-dir' $saveDirArg '--save-name' $saveName '--header' "Referer: $referer" '--del-after-done'
exit $LASTEXITCODE
