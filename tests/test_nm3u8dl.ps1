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
    Run-Test 'Layout: single entry nm3u8dl.bat exists and nm3u8dl.ps1 is removed' {
        Assert-True (Test-Path $batPath) 'nm3u8dl.bat must exist'
        Assert-True (-not (Test-Path $ps1Path)) 'nm3u8dl.ps1 must not exist'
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
            Assert-True (-not ($res.Stdout -match '<url>|<save-name>|位置參數|Videos|custom\.site')) 'usage must not contain removed positional or flag-value examples'
        }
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
