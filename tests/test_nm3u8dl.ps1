$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$batPath = Join-Path $repoRoot 'nm3u8dl.bat'
$ps1Path = Join-Path $repoRoot 'nm3u8dl.ps1'

if (-not (Test-Path $batPath)) {
    throw "nm3u8dl.bat not found at $batPath"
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

# Build temporary .NET console mock executables: N_m3u8DL-RE.exe, ffmpeg.exe, and ffprobe.exe
$tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("nm3u8dl_test_" + [System.Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
$mockExe = Join-Path $tempDir 'N_m3u8DL-RE.exe'
$mockFfmpegExe = Join-Path $tempDir 'ffmpeg.exe'
$mockFfprobeExe = Join-Path $tempDir 'ffprobe.exe'

$mockSource = @'
using System;
using System.Text;

public class Program
{
    public static int Main(string[] args)
    {
        Console.OutputEncoding = new UTF8Encoding(false);
        if (args.Length == 1 && args[0] == "--version")
        {
            string ver = Environment.GetEnvironmentVariable("MOCK_NM3U8DL_VERSION");
            if (ver == "__EMPTY__")
            {
                return 0;
            }
            if (string.IsNullOrEmpty(ver))
            {
                ver = "0.3.0-beta+mock";
            }
            Console.WriteLine(ver);
            return 0;
        }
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

$mockFfmpegSource = @'
using System;
using System.Text;

public class MockFfmpegProgram
{
    public static int Main(string[] args)
    {
        Console.OutputEncoding = new UTF8Encoding(false);
        if (args.Length == 1 && args[0] == "-version")
        {
            string ver = Environment.GetEnvironmentVariable("MOCK_FFMPEG_VERSION");
            if (ver == "__EMPTY__")
            {
                return 0;
            }
            if (!string.IsNullOrEmpty(ver))
            {
                Console.WriteLine(ver);
                return 0;
            }
            Console.WriteLine("ffmpeg version 7.1-mock Copyright (c) 2000-2026 the FFmpeg developers");
            Console.WriteLine("built with gcc 14.2.0 (Rev1, Built by MSYS2 project)");
            Console.WriteLine("configuration: --enable-gpl --enable-version3");
            return 0;
        }
        Console.WriteLine("FFMPEG_INVOKED=1");
        Console.WriteLine("FFMPEG_ARG_COUNT=" + args.Length);
        for (int i = 0; i < args.Length; i++)
        {
            Console.WriteLine("FFMPEG_ARG[" + i + "]=" + args[i]);
        }
        string codeStr = Environment.GetEnvironmentVariable("MOCK_FFMPEG_EXIT_CODE");
        int code;
        if (int.TryParse(codeStr, out code))
        {
            return code;
        }
        return 0;
    }
}
'@

$mockFfprobeSource = @'
using System;
using System.Text;

public class MockFfprobeProgram
{
    public static int Main(string[] args)
    {
        Console.OutputEncoding = new UTF8Encoding(false);
        string h = Environment.GetEnvironmentVariable("MOCK_FFPROBE_HEIGHT");
        if (h == "__EMPTY__")
        {
            return 0;
        }
        if (string.IsNullOrEmpty(h))
        {
            h = "1080";
        }
        Console.WriteLine(h);
        return 0;
    }
}
'@

Add-Type -TypeDefinition $mockSource -OutputAssembly $mockExe -OutputType ConsoleApplication
Add-Type -TypeDefinition $mockFfmpegSource -OutputAssembly $mockFfmpegExe -OutputType ConsoleApplication
Add-Type -TypeDefinition $mockFfprobeSource -OutputAssembly $mockFfprobeExe -OutputType ConsoleApplication

function Invoke-Bat {
    param(
        [string]$RawArgs = '',
        [string]$PathOverride = '',
        [string]$MockExitCode = '0',
        [string]$StdinText = $null,
        [string]$ScriptPath = $batPath,
        [hashtable]$EnvVars = @{}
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
        foreach ($key in $EnvVars.Keys) {
            $psi.EnvironmentVariables[$key] = [string]$EnvVars[$key]
        }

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
        $ffmpegArgs = New-Object System.Collections.Generic.List[string]
        $ffmpegInvoked = $false
        foreach ($line in ($stdout -split "`r?`n")) {
            if ($line -eq 'MOCK_INVOKED=1') {
                $invoked = $true
            } elseif ($line -match '^ARG\[\d+\]=(.*)$') {
                $parsedArgs.Add($Matches[1])
            } elseif ($line -eq 'FFMPEG_INVOKED=1') {
                $ffmpegInvoked = $true
            } elseif ($line -match '^FFMPEG_ARG\[\d+\]=(.*)$') {
                $ffmpegArgs.Add($Matches[1])
            }
        }

        return [pscustomobject]@{
            ExitCode      = $proc.ExitCode
            Stdout        = $stdout
            Stderr        = $stderr
            Invoked       = $invoked
            Args          = $parsedArgs.ToArray()
            FfmpegInvoked = $ffmpegInvoked
            FfmpegArgs    = $ffmpegArgs.ToArray()
        }
    } finally {
        if ($stdinFile -and (Test-Path $stdinFile)) {
            Remove-Item -Path $stdinFile -Force -ErrorAction SilentlyContinue
        }
    }
}

function Invoke-FromPowerShell {
    param(
        [string]$CommandLine,
        [string[]]$StdinLines = $null,
        [string]$FlagArgs = ''
    )

    if ($null -ne $StdinLines) {
        $inFile = Join-Path $tempDir ("ps_in_" + [System.Guid]::NewGuid().ToString('N') + '.txt')
        $outFile = Join-Path $tempDir ("ps_out_" + [System.Guid]::NewGuid().ToString('N') + '.txt')
        $errFile = Join-Path $tempDir ("ps_err_" + [System.Guid]::NewGuid().ToString('N') + '.txt')
        try {
            $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
            [System.IO.File]::WriteAllText($inFile, (($StdinLines -join "`r`n") + "`r`n"), $utf8NoBom)

            $oldPath = $env:PATH
            $env:PATH = "$tempDir;$repoRoot;$oldPath"
            try {
                $resolved = (Get-Command 'nm3u8dl' -ErrorAction Stop | Select-Object -First 1).Source
                Assert-Equal $resolved $batPath 'PowerShell must resolve nm3u8dl to nm3u8dl.bat'
                $spParams = @{
                    FilePath               = $resolved
                    RedirectStandardInput  = $inFile
                    RedirectStandardOutput = $outFile
                    RedirectStandardError  = $errFile
                    NoNewWindow            = $true
                    Wait                   = $true
                    PassThru               = $true
                }
                if (-not [string]::IsNullOrEmpty($FlagArgs)) {
                    $spParams['ArgumentList'] = $FlagArgs
                }
                $proc = Start-Process @spParams
            } finally {
                $env:PATH = $oldPath
            }

            $stdout = if (Test-Path $outFile) { [System.IO.File]::ReadAllText($outFile, [System.Text.Encoding]::UTF8) } else { '' }
            $stderr = if (Test-Path $errFile) { [System.IO.File]::ReadAllText($errFile, [System.Text.Encoding]::UTF8) } else { '' }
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
            Remove-Item -Path $inFile, $outFile, $errFile -Force -ErrorAction SilentlyContinue
        }
    }

    $prelude = "[Console]::InputEncoding = New-Object System.Text.UTF8Encoding(`$false); [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding(`$false)`r`n"
    $fullScript = $prelude + $CommandLine + "`r`nexit `$LASTEXITCODE"
    $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($fullScript))

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'powershell.exe'
    $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -EncodedCommand $encoded"
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardInput = $false
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $psi.EnvironmentVariables['PATH'] = "$tempDir;$repoRoot;$env:PATH"

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    [void]$proc.Start()

    $stdout = $proc.StandardOutput.ReadToEnd()
    $stderr = $proc.StandardError.ReadToEnd()
    if (-not $proc.WaitForExit(15000)) {
        try { $proc.Kill() } catch {}
        throw "PowerShell process timed out"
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
    Run-Test 'Layout: single entry nm3u8dl.bat exists and legacy scripts are removed' {
        Assert-True (Test-Path $batPath) 'nm3u8dl.bat must exist'
        Assert-True (-not (Test-Path $ps1Path)) 'nm3u8dl.ps1 must not exist'
        Assert-True (-not (Test-Path (Join-Path $repoRoot 'transfer.cmd'))) 'transfer.cmd must not exist'
        Assert-True (-not (Test-Path (Join-Path $repoRoot 'transfer_720.cmd'))) 'transfer_720.cmd must not exist'
    }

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

    foreach ($flag in @('/?', '-h', '--help')) {
        Run-Test "Help: flag ($flag) prints interactive-only usage without positional syntax and exits 0" {
            $res = Invoke-Bat -RawArgs $flag
            Assert-Equal $res.ExitCode 0 'exit code'
            Assert-True (-not $res.Invoked) 'mock must not be invoked'
            Assert-True ($res.Stdout -match 'D:\\') 'usage should mention default save-dir'
            Assert-True ($res.Stdout -match 'https://fc2stream\.tv/') 'usage should mention default referer'
            Assert-True ($res.Stdout -match '-d, --dir, --save-dir') 'usage should mention -d flag'
            Assert-True ($res.Stdout -match '-r, --referer') 'usage should mention -r flag'
            Assert-True ($res.Stdout -match '-a, --all') 'usage should mention -a flag'
            Assert-True ($res.Stdout -match '-t, --transfer') 'usage should mention -t/--transfer flag'
            Assert-True ($res.Stdout -match '-v, --version') 'usage should mention -v/--version flag'
            Assert-True (-not ($res.Stdout -match '<url>|<save-name>|位置參數|Videos|custom\.site')) 'usage must not contain removed positional or flag-value examples'
        }
    }

    foreach ($flag in @('-v', '--version', '-V', '--VERSION')) {
        Run-Test "Version: flag ($flag) prints N_m3u8DL-RE and first line of ffmpeg version only and exits 0" {
            $res = Invoke-Bat -RawArgs $flag
            Assert-Equal $res.ExitCode 0 'exit code'
            Assert-True (-not $res.Invoked) 'download mock must not be invoked'
            Assert-True (-not ($res.Stdout -match '繼續|continue')) 'must not pause'
            $lines = @($res.Stdout -split "`r?`n" | Where-Object { $_.Trim().Length -gt 0 })
            Assert-Equal $lines.Count 2 'should output exactly two non-empty lines'
            Assert-Equal $lines[0] 'N_m3u8DL-RE: 0.3.0-beta+mock' 'N_m3u8DL-RE version line'
            Assert-Equal $lines[1] 'ffmpeg: ffmpeg version 7.1-mock Copyright (c) 2000-2026 the FFmpeg developers' 'ffmpeg first version line'
            Assert-True (-not ($res.Stdout -match 'built with|configuration:')) 'must omit subsequent ffmpeg version lines'
        }
    }

    Run-Test 'Version: resolves N_m3u8DL-RE.exe and ffmpeg.exe from script directory containing spaces' {
        $system32 = Join-Path $env:SystemRoot 'System32'
        $spaceDir = Join-Path $tempDir 'dir with spaces'
        New-Item -ItemType Directory -Path $spaceDir -Force | Out-Null
        $localBat = Join-Path $spaceDir 'nm3u8dl.bat'
        Copy-Item -Path $batPath -Destination $localBat -Force
        Copy-Item -Path $mockExe -Destination (Join-Path $spaceDir 'N_m3u8DL-RE.exe') -Force
        Copy-Item -Path $mockFfmpegExe -Destination (Join-Path $spaceDir 'ffmpeg.exe') -Force

        $res = Invoke-Bat -RawArgs '--version' -PathOverride $system32 -ScriptPath $localBat
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True (-not $res.Invoked) 'download mock must not be invoked'
        $lines = @($res.Stdout -split "`r?`n" | Where-Object { $_.Trim().Length -gt 0 })
        Assert-Equal $lines.Count 2 'should output two version lines'
        Assert-Equal $lines[0] 'N_m3u8DL-RE: 0.3.0-beta+mock' 'local N_m3u8DL-RE version'
        Assert-Equal $lines[1] 'ffmpeg: ffmpeg version 7.1-mock Copyright (c) 2000-2026 the FFmpeg developers' 'local ffmpeg version'
    }

    Run-Test 'Version: reports missing N_m3u8DL-RE gracefully while still showing ffmpeg' {
        $system32 = Join-Path $env:SystemRoot 'System32'
        $ffmpegOnlyDir = Join-Path $tempDir 'ffmpeg_only'
        New-Item -ItemType Directory -Path $ffmpegOnlyDir -Force | Out-Null
        Copy-Item -Path $mockFfmpegExe -Destination (Join-Path $ffmpegOnlyDir 'ffmpeg.exe') -Force

        $res = Invoke-Bat -RawArgs '-v' -PathOverride "$ffmpegOnlyDir;$system32"
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True (-not $res.Invoked) 'download mock must not be invoked'
        $lines = @($res.Stdout -split "`r?`n" | Where-Object { $_.Trim().Length -gt 0 })
        Assert-Equal $lines.Count 2 'should output two lines'
        Assert-Equal $lines[0] 'N_m3u8DL-RE: 未找到' 'missing N_m3u8DL-RE status'
        Assert-Equal $lines[1] 'ffmpeg: ffmpeg version 7.1-mock Copyright (c) 2000-2026 the FFmpeg developers' 'available ffmpeg version'
    }

    Run-Test 'Version: reports missing ffmpeg gracefully while still showing N_m3u8DL-RE' {
        $system32 = Join-Path $env:SystemRoot 'System32'
        $nmOnlyDir = Join-Path $tempDir 'nm_only'
        New-Item -ItemType Directory -Path $nmOnlyDir -Force | Out-Null
        Copy-Item -Path $mockExe -Destination (Join-Path $nmOnlyDir 'N_m3u8DL-RE.exe') -Force

        $res = Invoke-Bat -RawArgs '-v' -PathOverride "$nmOnlyDir;$system32"
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True (-not $res.Invoked) 'download mock must not be invoked'
        $lines = @($res.Stdout -split "`r?`n" | Where-Object { $_.Trim().Length -gt 0 })
        Assert-Equal $lines.Count 2 'should output two lines'
        Assert-Equal $lines[0] 'N_m3u8DL-RE: 0.3.0-beta+mock' 'available N_m3u8DL-RE version'
        Assert-Equal $lines[1] 'ffmpeg: 未找到' 'missing ffmpeg status'
    }

    Run-Test 'Version: reports both missing when neither N_m3u8DL-RE nor ffmpeg is available' {
        $system32 = Join-Path $env:SystemRoot 'System32'
        $res = Invoke-Bat -RawArgs '--version' -PathOverride $system32
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True (-not $res.Invoked) 'download mock must not be invoked'
        $lines = @($res.Stdout -split "`r?`n" | Where-Object { $_.Trim().Length -gt 0 })
        Assert-Equal $lines.Count 2 'should output two lines'
        Assert-Equal $lines[0] 'N_m3u8DL-RE: 未找到' 'missing N_m3u8DL-RE status'
        Assert-Equal $lines[1] 'ffmpeg: 未找到' 'missing ffmpeg status'
    }

    Run-Test 'Version: reports 無法取得版本 when a located tool produces empty stdout' {
        $res1 = Invoke-Bat -RawArgs '--version' -EnvVars @{ MOCK_NM3U8DL_VERSION = '__EMPTY__' }
        Assert-Equal $res1.ExitCode 0 'exit code (empty N_m3u8DL-RE)'
        $lines1 = @($res1.Stdout -split "`r?`n" | Where-Object { $_.Trim().Length -gt 0 })
        Assert-Equal $lines1[0] 'N_m3u8DL-RE: 無法取得版本' 'empty N_m3u8DL-RE version fallback'
        Assert-Equal $lines1[1] 'ffmpeg: ffmpeg version 7.1-mock Copyright (c) 2000-2026 the FFmpeg developers' 'other tool still shown'

        $res2 = Invoke-Bat -RawArgs '--version' -EnvVars @{ MOCK_FFMPEG_VERSION = '__EMPTY__' }
        Assert-Equal $res2.ExitCode 0 'exit code (empty ffmpeg)'
        $lines2 = @($res2.Stdout -split "`r?`n" | Where-Object { $_.Trim().Length -gt 0 })
        Assert-Equal $lines2[0] 'N_m3u8DL-RE: 0.3.0-beta+mock' 'other tool still shown'
        Assert-Equal $lines2[1] 'ffmpeg: 無法取得版本' 'empty ffmpeg version fallback'
    }

    Run-Test 'Validation: single positional URL is rejected with interactive guidance' {
        $res = Invoke-Bat -RawArgs '"https://fc2stream.tv/stream/master.m3u8"'
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
        Assert-True ($res.Stdout -match '互動') 'should guide user to interactive mode'
        Assert-True (-not ($res.Stdout -match '繼續|continue')) 'must not pause'
    }

    Run-Test 'Validation: positional URL and save-name are rejected' {
        $res = Invoke-Bat -RawArgs '"https://fc2stream.tv/stream/master.m3u8" "tldc-069"'
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
    }

    Run-Test 'Validation: direct value after -d or -r is rejected' {
        foreach ($raw in @('-d "E:\Videos"', '-d "E:\Videos" -r', '-r "https://custom.site/"')) {
            $res = Invoke-Bat -RawArgs $raw
            Assert-True ($res.ExitCode -ne 0) "exit code must be non-zero for $raw"
            Assert-True (-not $res.Invoked) "mock must not be invoked for $raw"
            Assert-True ($res.Stdout -match 'ERROR') "should print error message for $raw"
        }
    }

    Run-Test 'Validation: empty quoted positional argument is rejected' {
        $res = Invoke-Bat -RawArgs '""'
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
    }

    Run-Test 'Validation: unrecognized flags (--unknown, -x) are rejected' {
        foreach ($badFlag in @('--unknown', '-x')) {
            $res = Invoke-Bat -RawArgs $badFlag
            Assert-True ($res.ExitCode -ne 0) "exit code must be non-zero for $badFlag"
            Assert-True (-not $res.Invoked) "mock must not be invoked for $badFlag"
            Assert-True ($res.Stdout -match 'ERROR') "should print error message for $badFlag"
        }
    }

    Run-Test 'Interactive: default no-arg prompts only URL and save-name and exits without pausing' {
        $stdin = "https://fc2stream.tv/stream/master.m3u8?a=1&b=2!x&p=%20`r`ntldc-069`r`n"
        $res = Invoke-Bat -StdinText $stdin
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-True (-not ($res.Stdout -match '請輸入儲存目錄')) 'must not prompt for save-dir by default'
        Assert-True (-not ($res.Stdout -match '請輸入 Referer 網址')) 'must not prompt for referer by default'
        Assert-True (-not ($res.Stdout -match '繼續|continue')) 'interactive mode must not pause before exit'
        Assert-ArgsEqual $res.Args @(
            'https://fc2stream.tv/stream/master.m3u8?a=1&b=2!x&p=%20',
            '--save-dir', 'D:\',
            '--save-name', 'tldc-069',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'interactive 2-step defaults'
    }

    Run-Test 'Interactive: -d (--dir/--save-dir) prompts save-dir only (not referer)' {
        foreach ($flag in @('-d', '--dir', '--save-dir')) {
            $stdin = "https://example.com/a.m3u8?x=1&y=2`r`nclip-d`r`nE:\Videos`r`n"
            $res = Invoke-Bat -RawArgs $flag -StdinText $stdin
            Assert-Equal $res.ExitCode 0 "exit code for $flag"
            Assert-True $res.Invoked "mock should be invoked for $flag"
            Assert-True ($res.Stdout -match '請輸入儲存目錄') "should prompt for save-dir for $flag"
            Assert-True (-not ($res.Stdout -match '請輸入 Referer 網址')) "must not prompt for referer for $flag"
            Assert-ArgsEqual $res.Args @(
                'https://example.com/a.m3u8?x=1&y=2',
                '--save-dir', 'E:\Videos',
                '--save-name', 'clip-d',
                '--header', 'Referer: https://fc2stream.tv/',
                '--del-after-done'
            ) "bat $flag prompt"
        }
    }

    Run-Test 'Interactive: -r (--referer) prompts referer only (not save-dir)' {
        foreach ($flag in @('-r', '--referer')) {
            $stdin = "https://example.com/a.m3u8`r`nclip-r`r`nhttps://custom.site/`r`n"
            $res = Invoke-Bat -RawArgs $flag -StdinText $stdin
            Assert-Equal $res.ExitCode 0 "exit code for $flag"
            Assert-True $res.Invoked "mock should be invoked for $flag"
            Assert-True (-not ($res.Stdout -match '請輸入儲存目錄')) "must not prompt for save-dir for $flag"
            Assert-True ($res.Stdout -match '請輸入 Referer 網址') "should prompt for referer for $flag"
            Assert-ArgsEqual $res.Args @(
                'https://example.com/a.m3u8',
                '--save-dir', 'D:\',
                '--save-name', 'clip-r',
                '--header', 'Referer: https://custom.site/',
                '--del-after-done'
            ) "bat $flag prompt"
        }
    }

    Run-Test 'Interactive: -a (--all) custom inputs (including pasted quotes and spaces) override defaults without pausing' {
        $stdin = "`"https://example.com/live/master.m3u8`"`r`n`"video part 1`"`r`n`"D:\My Videos\`"`r`n`"https://example.com/watch`"`r`n"
        $res = Invoke-Bat -RawArgs '-a' -StdinText $stdin
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-True (-not ($res.Stdout -match '繼續|continue')) 'interactive mode must not pause before exit'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/live/master.m3u8',
            '--save-dir', 'D:\My Videos\',
            '--save-name', 'video part 1',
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

    Run-Test 'Interactive: -r -d reversed flag order prompts both save-dir and referer' {
        $stdin = "https://example.com/x_,n,/master.m3u8?token=abc-123;v=1`r`nclip-rev`r`nE:\Videos`r`nhttps://custom.site/`r`n"
        $res = Invoke-Bat -RawArgs '-r -d' -StdinText $stdin
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/x_,n,/master.m3u8?token=abc-123;v=1',
            '--save-dir', 'E:\Videos',
            '--save-name', 'clip-rev',
            '--header', 'Referer: https://custom.site/',
            '--del-after-done'
        ) 'bat -r -d reversed order'
    }

    Run-Test 'Interactive: empty URL aborts without invoking exe, does not pause, and exits non-zero' {
        $res = Invoke-Bat -StdinText "`r`n"
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
        Assert-True (-not ($res.Stdout -match '繼續|continue')) 'interactive mode must not pause before exit'
    }

    Run-Test 'Interactive: empty save-name aborts without invoking exe, does not pause, and exits non-zero' {
        $res = Invoke-Bat -StdinText "https://fc2stream.tv/stream/master.m3u8`r`n`r`n"
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
        Assert-True (-not ($res.Stdout -match '繼續|continue')) 'interactive mode must not pause before exit'
    }

    Run-Test 'Executable: propagates non-zero exit code from N_m3u8DL-RE' {
        $res = Invoke-Bat -StdinText "https://fc2stream.tv/stream/master.m3u8`r`nfail-case`r`n" -MockExitCode '42'
        Assert-Equal $res.ExitCode 42 'propagated exit code'
        Assert-True $res.Invoked 'mock should be invoked'
    }

    Run-Test 'Executable: missing N_m3u8DL-RE prints clear error and exits non-zero' {
        $system32 = Join-Path $env:SystemRoot 'System32'
        $res = Invoke-Bat -StdinText "https://fc2stream.tv/stream/master.m3u8`r`nmissing-exe`r`n" -PathOverride $system32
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
        $res = Invoke-Bat -StdinText "https://fc2stream.tv/stream/master.m3u8`r`nlocal-exe`r`n" -PathOverride $system32 -ScriptPath $localBat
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

    Run-Test 'PowerShell PATH: nm3u8dl interactive preserves complex MOND-002 URL (, = & node=)' {
        $url = 'https://usercontent-media-cdn-w6d2kuc3ehpz4wnczfyz.latencywriter-uplink.com/engine/hls2-c/01/19092/tp2nc6b6szfd_,n,.urlset/master.m3u8?t=go-sw_MTyRJfhOmcKsBg9WCr40GL6i3ofFteKzM96_U&s=1797262330&e=14400&f=95462820&node=DSlNCfgK/0a13e5RSPOraXdWUboRwaMxJL8gsS1NYnQ=&i=36.236&sp=2500&asn=3462&q=n&rq=FKuVWZiYeuXFLdhbIOkphXCyGgHmefhskVtrmalo'
        $res = Invoke-FromPowerShell -CommandLine 'nm3u8dl' -StdinLines @($url, 'MOND-002')
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            $url,
            '--save-dir', 'D:\',
            '--save-name', 'MOND-002',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'PS PATH interactive MOND-002'
    }

    Run-Test 'PowerShell PATH: nm3u8dl interactive preserves START-690 URL with =' {
        $url = 'https://s1-s501740.97bf1.com/hls/gCWA5M69ckRNDnV14LzGFKkXaosy0wep/master.m3u8?token=7a3c41e5980e9cf4dcfefb799383ad82-1797366068-36.236.192.218-e84574f19e4bd8b242ae9531cf81c87c739668132160c7b1bcdff00155455a3c'
        $res = Invoke-FromPowerShell -CommandLine 'nm3u8dl' -StdinLines @($url, 'START-690')
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            $url,
            '--save-dir', 'D:\',
            '--save-name', 'START-690',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'PS PATH interactive START-690'
    }

    Run-Test 'PowerShell PATH: positional URL argument is rejected with non-zero exit code' {
        $res = Invoke-FromPowerShell -CommandLine 'nm3u8dl "https://example.com/a.m3u8"'
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
    }

    # --- Video transfer mode (-t / --transfer) tests ---
    $mediaDir = Join-Path $tempDir 'My Videos'
    New-Item -ItemType Directory -Path $mediaDir -Force | Out-Null
    $tsFile = Join-Path $mediaDir 'sample clip.ts'
    $mkvFile = Join-Path $mediaDir 'clip.MKV'
    $mp4File = Join-Path $mediaDir 'movie.mp4'
    $mp4UpperFile = Join-Path $mediaDir 'movie_upper.MP4'
    [System.IO.File]::WriteAllText($tsFile, 'dummy')
    [System.IO.File]::WriteAllText($mkvFile, 'dummy')
    [System.IO.File]::WriteAllText($mp4File, 'dummy')
    [System.IO.File]::WriteAllText($mp4UpperFile, 'dummy')

    foreach ($flag in @('-t', '--transfer', '-T', '--TRANSFER')) {
        Run-Test "Transfer: flag ($flag) downscales >720p non-MP4 input with scale=-2:720 and outputs .mp4" {
            $res = Invoke-Bat -RawArgs $flag -StdinText "`"$tsFile`"`r`n" -EnvVars @{ MOCK_FFPROBE_HEIGHT = '1080' }
            Assert-Equal $res.ExitCode 0 "exit code for $flag"
            Assert-True (-not $res.Invoked) "N_m3u8DL-RE must not be invoked for $flag"
            Assert-True $res.FfmpegInvoked "ffmpeg should be invoked for $flag"
            Assert-True (-not ($res.Stdout -match '繼續|continue')) 'must not pause'
            $expectedOut = Join-Path $mediaDir 'sample clip.mp4'
            Assert-ArgsEqual $res.FfmpegArgs @(
                '-hide_banner', '-stats',
                '-i', $tsFile,
                '-preset', 'veryfast',
                '-vf', 'scale=-2:720',
                '-crf', '28',
                '-c:a', 'copy',
                $expectedOut
            ) "ffmpeg args for $flag (1080p .ts)"
        }
    }

    Run-Test 'Transfer: height <= 720 (720 and 480) omits -vf and preserves original resolution' {
        foreach ($h in @('720', '480')) {
            $res = Invoke-Bat -RawArgs '-t' -StdinText "$mkvFile`r`n" -EnvVars @{ MOCK_FFPROBE_HEIGHT = $h }
            Assert-Equal $res.ExitCode 0 "exit code for height $h"
            Assert-True $res.FfmpegInvoked "ffmpeg should be invoked for height $h"
            $expectedOut = Join-Path $mediaDir 'clip.mp4'
            Assert-ArgsEqual $res.FfmpegArgs @(
                '-hide_banner', '-stats',
                '-i', $mkvFile,
                '-preset', 'veryfast',
                '-crf', '28',
                '-c:a', 'copy',
                $expectedOut
            ) "ffmpeg args without -vf for height $h"
        }
    }

    Run-Test 'Transfer: MP4 input >720p outputs _720p.mp4 without overwriting source' {
        foreach ($src in @($mp4File, $mp4UpperFile)) {
            $res = Invoke-Bat -RawArgs '--transfer' -StdinText "$src`r`n" -EnvVars @{ MOCK_FFPROBE_HEIGHT = '1080' }
            Assert-Equal $res.ExitCode 0 "exit code for $src"
            Assert-True $res.FfmpegInvoked "ffmpeg should be invoked for $src"
            $stem = [System.IO.Path]::GetFileNameWithoutExtension($src)
            $expectedOut = Join-Path $mediaDir ($stem + '_720p.mp4')
            Assert-ArgsEqual $res.FfmpegArgs @(
                '-hide_banner', '-stats',
                '-i', $src,
                '-preset', 'veryfast',
                '-vf', 'scale=-2:720',
                '-crf', '28',
                '-c:a', 'copy',
                $expectedOut
            ) "ffmpeg args for 1080p MP4 ($src)"
        }
    }

    Run-Test 'Transfer: MP4 input <=720p omits -vf and outputs _converted.mp4' {
        $res = Invoke-Bat -RawArgs '-t' -StdinText "$mp4File`r`n" -EnvVars @{ MOCK_FFPROBE_HEIGHT = '720' }
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.FfmpegInvoked 'ffmpeg should be invoked'
        $expectedOut = Join-Path $mediaDir 'movie_converted.mp4'
        Assert-ArgsEqual $res.FfmpegArgs @(
            '-hide_banner', '-stats',
            '-i', $mp4File,
            '-preset', 'veryfast',
            '-crf', '28',
            '-c:a', 'copy',
            $expectedOut
        ) 'ffmpeg args for 720p MP4'
    }

    Run-Test 'Transfer: falls back to ffmpeg min(720,ih) filter when ffprobe is missing' {
        $system32 = Join-Path $env:SystemRoot 'System32'
        $ffmpegNoProbeDir = Join-Path $tempDir 'ffmpeg_no_probe'
        New-Item -ItemType Directory -Path $ffmpegNoProbeDir -Force | Out-Null
        Copy-Item -Path $mockFfmpegExe -Destination (Join-Path $ffmpegNoProbeDir 'ffmpeg.exe') -Force

        $res = Invoke-Bat -RawArgs '-t' -StdinText "$mp4File`r`n" -PathOverride "$ffmpegNoProbeDir;$system32"
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.FfmpegInvoked 'ffmpeg should be invoked'
        $expectedOut = Join-Path $mediaDir 'movie_converted.mp4'
        Assert-ArgsEqual $res.FfmpegArgs @(
            '-hide_banner', '-stats',
            '-i', $mp4File,
            '-preset', 'veryfast',
            '-vf', "scale=-2:'min(720,ih)'",
            '-crf', '28',
            '-c:a', 'copy',
            $expectedOut
        ) 'fallback ffmpeg args when ffprobe missing'
    }

    Run-Test 'Transfer: falls back to ffmpeg min(720,ih) filter when ffprobe returns empty or non-numeric height' {
        foreach ($badHeight in @('__EMPTY__', 'N/A', '0')) {
            $res = Invoke-Bat -RawArgs '-t' -StdinText "$tsFile`r`n" -EnvVars @{ MOCK_FFPROBE_HEIGHT = $badHeight }
            Assert-Equal $res.ExitCode 0 "exit code for bad height $badHeight"
            Assert-True $res.FfmpegInvoked "ffmpeg should be invoked for $badHeight"
            $expectedOut = Join-Path $mediaDir 'sample clip.mp4'
            Assert-ArgsEqual $res.FfmpegArgs @(
                '-hide_banner', '-stats',
                '-i', $tsFile,
                '-preset', 'veryfast',
                '-vf', "scale=-2:'min(720,ih)'",
                '-crf', '28',
                '-c:a', 'copy',
                $expectedOut
            ) "fallback args for ffprobe height $badHeight"
        }
    }

    Run-Test 'Transfer: rejects empty input, missing file, and directory path without invoking ffmpeg' {
        foreach ($badInput in @('', (Join-Path $mediaDir 'does_not_exist.ts'), $mediaDir)) {
            $res = Invoke-Bat -RawArgs '-t' -StdinText "$badInput`r`n"
            Assert-True ($res.ExitCode -ne 0) "exit code must be non-zero for [$badInput]"
            Assert-True (-not $res.Invoked) 'N_m3u8DL-RE must not be invoked'
            Assert-True (-not $res.FfmpegInvoked) "ffmpeg must not be invoked for [$badInput]"
            Assert-True ($res.Stdout -match 'ERROR') "should print error for [$badInput]"
            Assert-True (-not ($res.Stdout -match '繼續|continue')) 'must not pause'
        }
    }

    Run-Test 'Transfer: missing ffmpeg reports clear error and exits non-zero' {
        $system32 = Join-Path $env:SystemRoot 'System32'
        $res = Invoke-Bat -RawArgs '-t' -StdinText "$tsFile`r`n" -PathOverride $system32
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.FfmpegInvoked) 'ffmpeg must not be invoked'
        Assert-True ($res.Stdout -match 'ffmpeg') 'error should mention ffmpeg'
    }

    Run-Test 'Transfer: propagates non-zero exit code from ffmpeg' {
        $res = Invoke-Bat -RawArgs '-t' -StdinText "$tsFile`r`n" -EnvVars @{ MOCK_FFPROBE_HEIGHT = '720'; MOCK_FFMPEG_EXIT_CODE = '17' }
        Assert-Equal $res.ExitCode 17 'propagated ffmpeg exit code'
        Assert-True $res.FfmpegInvoked 'ffmpeg should be invoked'
    }

    Run-Test 'Transfer: rejects combining -t/--transfer with download prompt flags (-d/-r/-a)' {
        foreach ($combo in @('-t -d', '-d -t', '-r --transfer', '-a -t', '--transfer --save-dir')) {
            $res = Invoke-Bat -RawArgs $combo
            Assert-True ($res.ExitCode -ne 0) "exit code must be non-zero for [$combo]"
            Assert-True (-not $res.Invoked) "N_m3u8DL-RE must not be invoked for [$combo]"
            Assert-True (-not $res.FfmpegInvoked) "ffmpeg must not be invoked for [$combo]"
            Assert-True ($res.Stdout -match 'ERROR') "should print error for [$combo]"
            Assert-True (-not ($res.Stdout -match '繼續|continue')) 'must not pause'
        }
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
