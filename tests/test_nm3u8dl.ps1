$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$batPath = Join-Path $repoRoot 'nm3u8dl.bat'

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
        $localBat = Join-Path $tempDir 'nm3u8dl.bat'
        Copy-Item -Path $batPath -Destination $localBat -Force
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

    Run-Test 'Interactive: pressing Enter for optional prompts applies defaults and pauses' {
        $stdin = "https://fc2stream.tv/stream/master.m3u8?a=1&b=2!x`r`ntldc-069`r`n`r`n`r`n`r`n"
        $res = Invoke-Bat -StdinText $stdin
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            'https://fc2stream.tv/stream/master.m3u8?a=1&b=2!x',
            '--save-dir', 'D:\',
            '--save-name', 'tldc-069',
            '--header', 'Referer: https://fc2stream.tv/',
            '--del-after-done'
        ) 'interactive defaults'
        Assert-True ($res.Stdout -match '繼續|continue') 'interactive mode should pause before exit'
    }

    Run-Test 'Interactive: custom inputs (including pasted quotes) override defaults and pause' {
        $stdin = "`"https://example.com/live/master.m3u8`"`r`n`"my clip 01`"`r`n`"E:\My Downloads\`"`r`n`"https://example.com/watch`"`r`n`r`n"
        $res = Invoke-Bat -StdinText $stdin
        Assert-Equal $res.ExitCode 0 'exit code'
        Assert-True $res.Invoked 'mock should be invoked'
        Assert-ArgsEqual $res.Args @(
            'https://example.com/live/master.m3u8',
            '--save-dir', 'E:\My Downloads\',
            '--save-name', 'my clip 01',
            '--header', 'Referer: https://example.com/watch',
            '--del-after-done'
        ) 'interactive custom values'
        Assert-True ($res.Stdout -match '繼續|continue') 'interactive mode should pause before exit'
    }

    Run-Test 'Interactive: empty URL aborts without invoking exe, pauses, and exits non-zero' {
        $stdin = "`r`n`r`n"
        $res = Invoke-Bat -StdinText $stdin
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
        Assert-True ($res.Stdout -match '繼續|continue') 'interactive mode should pause before exit'
    }

    Run-Test 'Interactive: empty save-name aborts without invoking exe, pauses, and exits non-zero' {
        $stdin = "https://fc2stream.tv/stream/master.m3u8`r`n`r`n`r`n"
        $res = Invoke-Bat -StdinText $stdin
        Assert-True ($res.ExitCode -ne 0) 'exit code must be non-zero'
        Assert-True (-not $res.Invoked) 'mock must not be invoked'
        Assert-True ($res.Stdout -match 'ERROR') 'should print error message'
        Assert-True ($res.Stdout -match '繼續|continue') 'interactive mode should pause before exit'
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
