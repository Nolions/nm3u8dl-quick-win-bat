$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$batPath = Join-Path $repoRoot 'nm3u8dl.bat'
$ps1Path = Join-Path $repoRoot 'nm3u8dl.ps1'

if (-not (Test-Path $batPath)) {
    throw "nm3u8dl.bat not found at $batPath"
}
if (-not (Test-Path $ps1Path)) {
    throw "nm3u8dl.ps1 not found at $ps1Path"
}

$passed = 0
$failed = 0

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) {
        throw "Assertion failed: $Message"
    }
}

function Assert-Equal {
    param($Actual, $Expected, [string]$Message)
    if ($Actual -ne $Expected) {
        throw "Assertion failed ($Message): expected [$Expected], actual [$Actual]"
    }
}

function Assert-ArgsEqual {
    param([string[]]$Actual, [string[]]$Expected, [string]$Message)
    Assert-Equal $Actual.Count $Expected.Count "$Message (arg count)"
    for ($i = 0; $i -lt $Expected.Count; $i++) {
        Assert-Equal $Actual[$i] $Expected[$i] "$Message (arg[$i])"
    }
}

function Run-Test {
    param([string]$Name, [scriptblock]$Body)
    try {
        & $Body
        Write-Host "[PASS] $Name" -ForegroundColor Green
        $script:passed++
    } catch {
        Write-Host "[FAIL] $Name -> $($_.Exception.Message)" -ForegroundColor Red
        $script:failed++
    }
}

# Build a temporary .NET console mock executable named N_m3u8DL-RE.exe
$tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("nm3u8dl_test_" + [System.Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
$mockExe = Join-Path $tempDir 'N_m3u8DL-RE.exe'

$mockSource = @'
using System;
using System.Text;

public class Program
{
    public static int Main(string[] args)
    {
        Console.OutputEncoding = new UTF8Encoding(false);
        Console.WriteLine("MOCK_INVOKED=1");
        Console.WriteLine("ARG_COUNT=" + args.Length);
        for (int i = 0; i < args.Length; i++)
        {
            Console.WriteLine("ARG[" + i + "]=" + args[i]);
        }
        string codeStr = Environment.GetEnvironmentVariable("MOCK_EXIT_CODE");
        int code;
        if (int.TryParse(codeStr, out code))
        {
            return code;
        }
        return 0;
    }
}
'@

Add-Type -TypeDefinition $mockSource -OutputAssembly $mockExe -OutputType ConsoleApplication

function Invoke-Bat {
    param(
        [string]$RawArgs = '',
        [string]$PathOverride = '',
        [string]$MockExitCode = '0',
        [string]$StdinText = $null,
        [string]$ScriptPath = $batPath
    )

    $stdinFile = $null
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = 'cmd.exe'

        $cmdInner = "`"$ScriptPath`""
        if (-not [string]::IsNullOrEmpty($RawArgs)) {
            $cmdInner = "$cmdInner $RawArgs"
        }
        if ($null -ne $StdinText) {
            $stdinFile = Join-Path $tempDir ("stdin_" + [System.Guid]::NewGuid().ToString('N') + '.txt')
            [System.IO.File]::WriteAllText($stdinFile, $StdinText, (New-Object System.Text.UTF8Encoding($false)))
            $cmdInner = "$cmdInner < `"$stdinFile`""
        }

        $psi.Arguments = "/d /c `"$cmdInner`""
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.RedirectStandardInput = $false
        $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
        $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8

        if ([string]::IsNullOrEmpty($PathOverride)) {
            $psi.EnvironmentVariables['PATH'] = "$tempDir;$env:PATH"
        } else {
            $psi.EnvironmentVariables['PATH'] = $PathOverride
        }
        $psi.EnvironmentVariables['MOCK_EXIT_CODE'] = $MockExitCode

        $proc = New-Object System.Diagnostics.Process
        $proc.StartInfo = $psi
        [void]$proc.Start()

        $stdout = $proc.StandardOutput.ReadToEnd()
        $stderr = $proc.StandardError.ReadToEnd()
        if (-not $proc.WaitForExit(10000)) {
            try { $proc.Kill() } catch {}
            throw "Process timed out (likely blocked on unexpected pause or prompt)"
        }

        $parsedArgs = New-Object System.Collections.Generic.List[string]
        $invoked = $false
        foreach ($line in ($stdout -split "`r?`n")) {
            if ($line -eq 'MOCK_INVOKED=1') {
                $invoked = $true
            } elseif ($line -match '^ARG\[\d+\]=(.*)$') {
                $parsedArgs.Add($Matches[1])
            }
        }

        return [pscustomobject]@{
            ExitCode = $proc.ExitCode
            Stdout   = $stdout
            Stderr   = $stderr
            Invoked  = $invoked
            Args     = $parsedArgs.ToArray()
        }
    } finally {
        if ($stdinFile -and (Test-Path $stdinFile)) {
            Remove-Item -Path $stdinFile -Force -ErrorAction SilentlyContinue
        }
    }
}

function Invoke-Ps {
    param(
        [string]$CommandLine,
        [string]$PathOverride = '',
        [string]$MockExitCode = '0',
        [string]$StdinText = $null
    )

    $prelude = "[Console]::InputEncoding = New-Object System.Text.UTF8Encoding(`$false); [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding(`$false)`r`n"
    $fullScript = $prelude + $CommandLine + "`r`nexit `$LASTEXITCODE"
    $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($fullScript))

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'powershell.exe'
    $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -EncodedCommand $encoded"
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardInput = ($null -ne $StdinText)
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8

    if ([string]::IsNullOrEmpty($PathOverride)) {
        $psi.EnvironmentVariables['PATH'] = "$tempDir;$repoRoot;$env:PATH"
    } else {
        $psi.EnvironmentVariables['PATH'] = $PathOverride
    }
    $psi.EnvironmentVariables['MOCK_EXIT_CODE'] = $MockExitCode

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    [void]$proc.Start()

    if ($null -ne $StdinText) {
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        $bytes = $utf8NoBom.GetBytes($StdinText)
        $proc.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
        $proc.StandardInput.BaseStream.Flush()
        $proc.StandardInput.Close()
    }

    $stdout = $proc.StandardOutput.ReadToEnd()
    $stderr = $proc.StandardError.ReadToEnd()
    if (-not $proc.WaitForExit(15000)) {
        try { $proc.Kill() } catch {}
        throw "PowerShell process timed out (likely blocked on unexpected prompt)"
    }

    $parsedArgs = New-Object System.Collections.Generic.List[string]
    $invoked = $false
    foreach ($line in ($stdout -split "`r?`n")) {
        if ($line -eq 'MOCK_INVOKED=1') {
            $invoked = $true
        } elseif ($line -match '^ARG\[\d+\]=(.*)$') {
            $parsedArgs.Add($Matches[1])
        }
    }

    return [pscustomobject]@{
        ExitCode = $proc.ExitCode
        Stdout   = $stdout
        Stderr   = $stderr
        Invoked  = $invoked
        Args     = $parsedArgs.ToArray()
    }
}

try {
    Run-Test 'Encoding: nm3u8dl.bat is UTF-8 without BOM and uses CRLF' {
        $bytes = [System.IO.File]::ReadAllBytes($batPath)
        Assert-True ($bytes.Length -ge 3) 'File should not be empty'
        $hasBom = ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
        Assert-True (-not $hasBom) 'File must not have UTF-8 BOM'
        $rawText = [System.Text.Encoding]::UTF8.GetString($bytes)
        Assert-True ($rawText.Contains("`r`n")) 'File must contain CRLF line endings'
        $bareLf = [regex]::IsMatch($rawText, '(?<!\r)\n')
        Assert-True (-not $bareLf) 'File must not contain bare LF line endings'
    }

    Run-Test 'CLI: required arguments only apply default save-dir (D:\) and referer' {
        $res = Invoke-Bat -RawArgs '"https://fc2stream.tv/stream/master.m3u8" "tldc-069"'
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            'https://fc2stream.tv/stream/master.m3u8',
            '--save-dir', 'D:\',
            '--save-name', 'tldc-069',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'default args'
    }

    Run-Test 'CLI: all four positional arguments override defaults' {
        $res = Invoke-Bat -RawArgs '"https://example.com/live/master.m3u8" "clip-01" "E:\Downloads" "https://example.com/"'
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/live/master.m3u8',
            '--save-dir', 'E:\Downloads',
            '--save-name', 'clip-01',
            '--header', 'Referer: https://example.com/',
            '--del-after-done'
        ) 'all 4 args'
    }

    Run-Test 'CLI: custom save-dir with default referer' {
        $res = Invoke-Bat -RawArgs '"https://example.com/master.m3u8" "clip-02" "E:\Videos"'
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/master.m3u8',
            '--save-dir', 'E:\Videos',
            '--save-name', 'clip-02',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) '3 args'
    }

    Run-Test 'CLI: empty save-dir placeholder applies default D:\ and custom referer' {
        $res = Invoke-Bat -RawArgs '"https://example.com/master.m3u8" "clip-03" "" "https://custom.site/"'
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/master.m3u8',
            '--save-dir', 'D:\',
            '--save-name', 'clip-03',
            '--header', 'Referer: https://custom.site/',
            '--del-after-done'
        ) 'empty save-dir placeholder'
    }

    Run-Test 'CLI: spaces in save-dir (with trailing backslash) and save-name' {
        $res = Invoke-Bat -RawArgs '"https://example.com/master.m3u8" "video part 1" "D:\My Videos\" "https://another.example/watch"'
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/master.m3u8',
            '--save-dir', 'D:\My Videos\',
            '--save-name', 'video part 1',
            '--header', 'Referer: https://another.example/watch',
            '--del-after-done'
        ) 'spaces and trailing backslash'
    }

    Run-Test 'CLI: URL containing ?, &, =, ! characters is preserved intact' {
        $url = 'https://example.com/a.m3u8?token=1&sig=ab!c'
        $res = Invoke-Bat -RawArgs "`"$url`" `"special-url`""
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            $url,
            '--save-dir', 'D:\',
            '--save-name', 'special-url',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'special chars in URL'
    }

    foreach ($flag in @('/?', '-h', '--help')) {
        Run-Test "CLI: help flag ($flag) prints usage and exits 0 without invoking exe" {
            $res = Invoke-Bat -RawArgs $flag
            Assert-Equal $res.ExitCode 0 'exit code'
            Assert-True (-not $res.Invoked) 'mock must not be invoked'
            Assert-True ($res.Stdout -match 'D:\\') 'usage should mention default save-dir'
            Assert-True ($res.Stdout -match 'https://fc2stream\.tv/') 'usage should mention default referer'
        }
    }

    Run-Test 'CLI: missing save-name exits non-zero without invoking exe' {
        $res = Invoke-Bat -RawArgs '"https://fc2stream.tv/stream/master.m3u8"'
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
    }

    Run-Test 'CLI: empty url with save-name exits non-zero without invoking exe' {
        $res = Invoke-Bat -RawArgs '"" "only-name"'
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
    }

    Run-Test 'CLI: propagates non-zero exit code from N_m3u8DL-RE' {
        $res = Invoke-Bat -RawArgs '"https://fc2stream.tv/stream/master.m3u8" "fail-case"' -MockExitCode '42'
        Assert-Equal $res.ExitCode 42 'propagated exit code'
        Assert-True $res.Invoked 'mock should be invoked'
    }

    Run-Test 'Executable: missing N_m3u8DL-RE prints clear error and exits non-zero' {
        $system32 = Join-Path $env:SystemRoot 'System32'
        $res = Invoke-Bat -RawArgs '"https://fc2stream.tv/stream/master.m3u8" "missing-exe"' -PathOverride $system32
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'N_m3u8DL-RE') 'error message should mention N_m3u8DL-RE'
    }

    Run-Test 'Executable: resolves N_m3u8DL-RE.exe from script directory even when absent from PATH' {
        $system32 = Join-Path $env:SystemRoot 'System32'
        $localDir = Join-Path $tempDir 'local_bat_only'
        New-Item -ItemType Directory -Path $localDir -Force | Out-Null
        $localBat = Join-Path $localDir 'nm3u8dl.bat'
        Copy-Item -Path $batPath -Destination $localBat -Force
        Copy-Item -Path $mockExe -Destination (Join-Path $localDir 'N_m3u8DL-RE.exe') -Force
        $res = Invoke-Bat -RawArgs '"https://fc2stream.tv/stream/master.m3u8" "local-exe"' -PathOverride $system32 -ScriptPath $localBat
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'same-directory mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            'https://fc2stream.tv/stream/master.m3u8',
            '--save-dir', 'D:\',
            '--save-name', 'local-exe',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'local exe args'
    }

    Run-Test 'CLI: URL containing unquoted =, ,, ; characters is preserved intact' {
        $url = 'https://example.com/x_,n,/master.m3u8?token=abc-123;v=1'
        $res = Invoke-Bat -RawArgs "$url START-690"
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            $url,
            '--save-dir', 'D:\',
            '--save-name', 'START-690',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'unquoted = , ; in URL'
    }

    Run-Test 'CLI: quoted URL containing ?, &, =, ,, ;, !, %20 is preserved intact' {
        $url = 'https://example.com/a_,n,.m3u8?token=1&sig=ab!c;v=2&x=%20'
        $res = Invoke-Bat -RawArgs "`"$url`" `"pct-url`""
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            $url,
            '--save-dir', 'D:\',
            '--save-name', 'pct-url',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'quoted special chars including %20'
    }

    Run-Test 'CLI: PowerShell direct call to nm3u8dl.bat preserves START-690 URL with =' {
        $url = 'https://s1-s501740.97bf1.com/hls/gCWA5M69ckRNDnV14LzGFKkXaosy0wep/master.m3u8?token=7a3c41e5980e9cf4dcfefb799383ad82-1797366068-36.236.192.218-e84574f19e4bd8b242ae9531cf81c87c739668132160c7b1bcdff00155455a3c'
        $res = Invoke-Ps -CommandLine "& '$batPath' `"$url`" `"START-690`""
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            $url,
            '--save-dir', 'D:\',
            '--save-name', 'START-690',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'PS -> bat URL with ='
    }

    Run-Test 'CLI: unrecognized flag prints error and exits non-zero' {
        $res = Invoke-Bat -RawArgs '--unknown'
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
    }

    Run-Test 'CLI: positional URL + save-name combined with -r flag overrides referer' {
        $res = Invoke-Bat -RawArgs '"https://example.com/master.m3u8" "clip-flag" -r "https://custom.site/"'
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/master.m3u8',
            '--save-dir', 'D:\',
            '--save-name', 'clip-flag',
            '--header', 'Referer: https://custom.site/',
            '--del-after-done'
        ) 'bat CLI + -r flag'
    }

    Run-Test 'Interactive: default no-arg prompts only URL and save-name and exits without pausing' {
        $stdin = "https://fc2stream.tv/stream/master.m3u8?a=1&b=2!x`r`ntldc-069`r`n"
        $res = Invoke-Bat -StdinText $stdin
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-True (-not ($res.Stdout -match '請輸入儲存目錄')) 'must not prompt for save-dir by default'
        Assert-True (-not ($res.Stdout -match '請輸入 Referer 網址')) 'must not prompt for referer by default'
        Assert-True (-not ($res.Stdout -match '繼續|continue')) 'interactive mode must not pause before exit'
        Assert-ArgsEqual $res.Args @(
            'https://fc2stream.tv/stream/master.m3u8?a=1&b=2!x',
            '--save-dir', 'D:\',
            '--save-name', 'tldc-069',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'interactive 2-step defaults'
    }

    Run-Test 'Interactive: -d prompts save-dir only (not referer)' {
        $stdin = "https://example.com/a.m3u8?x=1&y=2`r`nclip-d`r`nE:\Videos`r`n"
        $res = Invoke-Bat -RawArgs '-d' -StdinText $stdin
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-True ($res.Stdout -match '請輸入儲存目錄') 'should prompt for save-dir'
        Assert-True (-not ($res.Stdout -match '請輸入 Referer 網址')) 'must not prompt for referer'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/a.m3u8?x=1&y=2',
            '--save-dir', 'E:\Videos',
            '--save-name', 'clip-d',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'bat -d prompt'
    }

    Run-Test 'Interactive: -r prompts referer only (not save-dir)' {
        $stdin = "https://example.com/a.m3u8`r`nclip-r`r`nhttps://custom.site/`r`n"
        $res = Invoke-Bat -RawArgs '-r' -StdinText $stdin
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-True (-not ($res.Stdout -match '請輸入儲存目錄')) 'must not prompt for save-dir'
        Assert-True ($res.Stdout -match '請輸入 Referer 網址') 'should prompt for referer'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/a.m3u8',
            '--save-dir', 'D:\',
            '--save-name', 'clip-r',
            '--header', 'Referer: https://custom.site/',
            '--del-after-done'
        ) 'bat -r prompt'
    }

    Run-Test 'Interactive: -a custom inputs (including pasted quotes) override defaults without pausing' {
        $stdin = "`"https://example.com/live/master.m3u8`"`r`n`"my clip 01`"`r`n`"E:\My Downloads\`"`r`n`"https://example.com/watch`"`r`n"
        $res = Invoke-Bat -RawArgs '-a' -StdinText $stdin
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-True (-not ($res.Stdout -match '繼續|continue')) 'interactive mode must not pause before exit'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/live/master.m3u8',
            '--save-dir', 'E:\My Downloads\',
            '--save-name', 'my clip 01',
            '--header', 'Referer: https://example.com/watch',
            '--del-after-done'
        ) 'interactive -a custom values'
    }

    Run-Test 'Interactive: -d -r pressing Enter uses defaults without pausing' {
        $stdin = "https://example.com/a.m3u8`r`nclip-def`r`n`r`n`r`n"
        $res = Invoke-Bat -RawArgs '-d -r' -StdinText $stdin
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/a.m3u8',
            '--save-dir', 'D:\',
            '--save-name', 'clip-def',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'bat -d -r defaults'
    }

    Run-Test 'Interactive: -d <value> -r uses direct save-dir and prompts referer' {
        $stdin = "https://example.com/a.m3u8?t=1&s=2`r`nclip-combo`r`nhttps://custom.site/`r`n"
        $res = Invoke-Bat -RawArgs '-d "E:\Videos" -r' -StdinText $stdin
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-True (-not ($res.Stdout -match '請輸入儲存目錄')) 'must not prompt for save-dir when value supplied'
        Assert-True ($res.Stdout -match '請輸入 Referer 網址') 'should prompt for referer'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/a.m3u8?t=1&s=2',
            '--save-dir', 'E:\Videos',
            '--save-name', 'clip-combo',
            '--header', 'Referer: https://custom.site/',
            '--del-after-done'
        ) 'bat -d value -r combo'
    }

    Run-Test 'Interactive: empty URL aborts without invoking exe, does not pause, and exits non-zero' {
        $stdin = "`r`n"
        $res = Invoke-Bat -StdinText $stdin
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
        Assert-True (-not ($res.Stdout -match '繼續|continue')) 'interactive mode must not pause before exit'
    }

    Run-Test 'Interactive: empty save-name aborts without invoking exe, does not pause, and exits non-zero' {
        $stdin = "https://fc2stream.tv/stream/master.m3u8`r`n`r`n"
        $res = Invoke-Bat -StdinText $stdin
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
        Assert-True (-not ($res.Stdout -match '繼續|continue')) 'interactive mode must not pause before exit'
    }

    # --- PowerShell wrapper (nm3u8dl.ps1) test suite ---

    Run-Test 'PS1 Encoding: nm3u8dl.ps1 is UTF-8 with BOM and uses CRLF' {
        $bytes = [System.IO.File]::ReadAllBytes($ps1Path)
        Assert-True ($bytes.Length -ge 3) 'File should not be empty'
        $hasBom = ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
        Assert-True $hasBom 'File must have UTF-8 BOM for PowerShell 5.1'
        $rawText = [System.Text.Encoding]::UTF8.GetString($bytes, 3, $bytes.Length - 3)
        Assert-True ($rawText.Contains("`r`n")) 'File must contain CRLF line endings'
        $bareLf = [regex]::IsMatch($rawText, '(?<!\r)\n')
        Assert-True (-not $bareLf) 'File must not contain bare LF line endings'
    }

    Run-Test 'PS1 PATH: nm3u8dl resolves to nm3u8dl.ps1 and preserves complex MOND-002 URL (, = & node=)' {
        $url = 'https://usercontent-media-cdn-w6d2kuc3ehpz4wnczfyz.latencywriter-uplink.com/engine/hls2-c/01/19092/tp2nc6b6szfd_,n,.urlset/master.m3u8?t=go-sw_MTyRJfhOmcKsBg9WCr40GL6i3ofFteKzM96_U&s=1797262330&e=14400&f=95462820&node=DSlNCfgK/0a13e5RSPOraXdWUboRwaMxJL8gsS1NYnQ=&i=36.236&sp=2500&asn=3462&q=n&rq=FKuVWZiYeuXFLdhbIOkphXCyGgHmefhskVtrmalo'
        $res = Invoke-Ps -CommandLine "nm3u8dl `"$url`" `"MOND-002`""
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True (-not ($res.Stderr -match 'not recognized|MODULE_NOT_FOUND|Error')) 'stderr must not contain command-splitting errors'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            $url,
            '--save-dir', 'D:\',
            '--save-name', 'MOND-002',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'MOND-002 complex URL via PATH'
    }

    Run-Test 'PS1 CLI: all four positional arguments and special URL chars (? & = , ; ! %20)' {
        $url = 'https://example.com/a_,n,.m3u8?token=1&sig=ab!c;v=2&x=%20'
        $res = Invoke-Ps -CommandLine "nm3u8dl `"$url`" `"clip-01`" `"E:\Downloads`" `"https://example.com/`""
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            $url,
            '--save-dir', 'E:\Downloads',
            '--save-name', 'clip-01',
            '--header', 'Referer: https://example.com/',
            '--del-after-done'
        ) 'ps1 4 args'
    }

    Run-Test 'PS1 CLI: custom save-dir with default referer' {
        $res = Invoke-Ps -CommandLine 'nm3u8dl "https://example.com/master.m3u8" "clip-02" "E:\Videos"'
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/master.m3u8',
            '--save-dir', 'E:\Videos',
            '--save-name', 'clip-02',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'ps1 3 args'
    }

    Run-Test 'PS1 CLI: empty save-dir placeholder applies default D:\ and custom referer' {
        $res = Invoke-Ps -CommandLine 'nm3u8dl "https://example.com/master.m3u8?token=1&b=2" "clip-03" "" "https://custom.site/"'
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/master.m3u8?token=1&b=2',
            '--save-dir', 'D:\',
            '--save-name', 'clip-03',
            '--header', 'Referer: https://custom.site/',
            '--del-after-done'
        ) 'ps1 empty save-dir placeholder'
    }

    Run-Test 'PS1 CLI: spaces in save-dir (with trailing backslash) and save-name' {
        $res = Invoke-Ps -CommandLine 'nm3u8dl "https://example.com/master.m3u8" "video part 1" "D:\My Videos\" "https://another.example/watch"'
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/master.m3u8',
            '--save-dir', 'D:\My Videos\',
            '--save-name', 'video part 1',
            '--header', 'Referer: https://another.example/watch',
            '--del-after-done'
        ) 'ps1 spaces and trailing backslash'
    }

    foreach ($flag in @('/?', '-h', '--help')) {
        Run-Test "PS1 CLI: help flag ($flag) prints usage and exits 0 without invoking exe" {
            $res = Invoke-Ps -CommandLine "nm3u8dl $flag"
            Assert-Equal $res.ExitCode 0 'exit code'
            Assert-True (-not $res.Invoked) 'mock must not be invoked'
            Assert-True ($res.Stdout -match 'D:\\') 'usage should mention default save-dir'
            Assert-True ($res.Stdout -match 'https://fc2stream\.tv/') 'usage should mention default referer'
        }
    }

    Run-Test 'PS1 CLI: missing save-name exits non-zero without invoking exe' {
        $res = Invoke-Ps -CommandLine 'nm3u8dl "https://fc2stream.tv/stream/master.m3u8"'
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
    }

    Run-Test 'PS1 CLI: empty url with save-name exits non-zero without invoking exe' {
        $res = Invoke-Ps -CommandLine 'nm3u8dl "" "only-name"'
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
    }

    Run-Test 'PS1 CLI: unrecognized flag prints error and exits non-zero' {
        $res = Invoke-Ps -CommandLine 'nm3u8dl --unknown'
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
    }

    Run-Test 'PS1 CLI: propagates non-zero exit code from N_m3u8DL-RE' {
        $res = Invoke-Ps -CommandLine 'nm3u8dl "https://fc2stream.tv/stream/master.m3u8" "fail-case"' -MockExitCode '42'
        Assert-Equal $res.ExitCode 42 'propagated exit code'
        Assert-True $res.Invoked 'mock should be invoked'
    }

    Run-Test 'PS1 Executable: missing N_m3u8DL-RE prints clear error and exits non-zero' {
        $system32 = Join-Path $env:SystemRoot 'System32'
        $res = Invoke-Ps -CommandLine "& '$ps1Path' 'https://fc2stream.tv/stream/master.m3u8' 'missing-exe'" -PathOverride "$system32;$repoRoot"
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'N_m3u8DL-RE') 'error message should mention N_m3u8DL-RE'
    }

    Run-Test 'PS1 Executable: resolves N_m3u8DL-RE.exe from script directory even when absent from PATH' {
        $system32 = Join-Path $env:SystemRoot 'System32'
        $localDir = Join-Path $tempDir 'local_ps1_only'
        New-Item -ItemType Directory -Path $localDir -Force | Out-Null
        $localPs1 = Join-Path $localDir 'nm3u8dl.ps1'
        Copy-Item -Path $ps1Path -Destination $localPs1 -Force
        Copy-Item -Path $mockExe -Destination (Join-Path $localDir 'N_m3u8DL-RE.exe') -Force
        $res = Invoke-Ps -CommandLine "& '$localPs1' 'https://fc2stream.tv/stream/master.m3u8' 'local-exe'" -PathOverride $system32
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'same-directory mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            'https://fc2stream.tv/stream/master.m3u8',
            '--save-dir', 'D:\',
            '--save-name', 'local-exe',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'ps1 local exe args'
    }

    Run-Test 'PS1 Interactive: default no-arg prompts only URL and save-name and exits without pausing' {
        $url = 'https://cdn.example/tp2nc6b6szfd_,n,.urlset/master.m3u8?t=1&s=2&node=abc='
        $stdin = "$url`r`nMOND-002`r`n"
        $res = Invoke-Ps -CommandLine 'nm3u8dl' -StdinText $stdin
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-True (-not ($res.Stdout -match '請輸入儲存目錄')) 'must not prompt for save-dir by default'
        Assert-True (-not ($res.Stdout -match '請輸入 Referer 網址')) 'must not prompt for referer by default'
        Assert-True (-not ($res.Stdout -match '繼續|continue')) 'must not pause before exit'
        Assert-ArgsEqual $res.Args @(
            $url,
            '--save-dir', 'D:\',
            '--save-name', 'MOND-002',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'ps1 2-step interactive'
    }

    Run-Test 'PS1 Interactive: -d prompts save-dir only (not referer)' {
        $stdin = "https://example.com/a.m3u8?x=1&y=2`r`nclip-d`r`nE:\Videos`r`n"
        $res = Invoke-Ps -CommandLine 'nm3u8dl -d' -StdinText $stdin
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-True ($res.Stdout -match '請輸入儲存目錄') 'should prompt for save-dir'
        Assert-True (-not ($res.Stdout -match '請輸入 Referer 網址')) 'must not prompt for referer'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/a.m3u8?x=1&y=2',
            '--save-dir', 'E:\Videos',
            '--save-name', 'clip-d',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'ps1 -d prompt'
    }

    Run-Test 'PS1 Interactive: -r prompts referer only (not save-dir)' {
        $stdin = "https://example.com/a.m3u8`r`nclip-r`r`nhttps://custom.site/`r`n"
        $res = Invoke-Ps -CommandLine 'nm3u8dl -r' -StdinText $stdin
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-True (-not ($res.Stdout -match '請輸入儲存目錄')) 'must not prompt for save-dir'
        Assert-True ($res.Stdout -match '請輸入 Referer 網址') 'should prompt for referer'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/a.m3u8',
            '--save-dir', 'D:\',
            '--save-name', 'clip-r',
            '--header', 'Referer: https://custom.site/',
            '--del-after-done'
        ) 'ps1 -r prompt'
    }

    Run-Test 'PS1 Interactive: -a prompts all four fields and strips pasted quotes' {
        $stdin = "`"https://example.com/live/master.m3u8`"`r`n`"my clip 01`"`r`n`"E:\My Downloads\`"`r`n`"https://example.com/watch`"`r`n"
        $res = Invoke-Ps -CommandLine 'nm3u8dl -a' -StdinText $stdin
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/live/master.m3u8',
            '--save-dir', 'E:\My Downloads\',
            '--save-name', 'my clip 01',
            '--header', 'Referer: https://example.com/watch',
            '--del-after-done'
        ) 'ps1 -a all prompts'
    }

    Run-Test 'PS1 Interactive: -d <value> -r uses direct save-dir and prompts referer' {
        $stdin = "https://example.com/a.m3u8?t=1&s=2`r`nclip-combo`r`nhttps://custom.site/`r`n"
        $res = Invoke-Ps -CommandLine 'nm3u8dl -d "E:\Videos" -r' -StdinText $stdin
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-True (-not ($res.Stdout -match '請輸入儲存目錄')) 'must not prompt for save-dir when value supplied'
        Assert-True ($res.Stdout -match '請輸入 Referer 網址') 'should prompt for referer'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/a.m3u8?t=1&s=2',
            '--save-dir', 'E:\Videos',
            '--save-name', 'clip-combo',
            '--header', 'Referer: https://custom.site/',
            '--del-after-done'
        ) 'ps1 -d value -r combo'
    }

    Run-Test 'PS1 Interactive: -d -r pressing Enter uses defaults' {
        $stdin = "https://example.com/a.m3u8`r`nclip-def`r`n`r`n`r`n"
        $res = Invoke-Ps -CommandLine 'nm3u8dl -d -r' -StdinText $stdin
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/a.m3u8',
            '--save-dir', 'D:\',
            '--save-name', 'clip-def',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'ps1 -d -r defaults'
    }

    Run-Test 'PS1 Interactive: empty URL aborts without invoking exe and exits non-zero' {
        $res = Invoke-Ps -CommandLine 'nm3u8dl' -StdinText "`r`n"
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
    }

    Run-Test 'PS1 Interactive: empty save-name aborts without invoking exe and exits non-zero' {
        $res = Invoke-Ps -CommandLine 'nm3u8dl' -StdinText "https://example.com/a.m3u8`r`n`r`n"
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
    }
} finally {
    if (Test-Path $tempDir) {
        Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host ""
Write-Host "Summary: $passed passed, $failed failed"
if ($failed -gt 0) {
    exit 1
}
exit 0
