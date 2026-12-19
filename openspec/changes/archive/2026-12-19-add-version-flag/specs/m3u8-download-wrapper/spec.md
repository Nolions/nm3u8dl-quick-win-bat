# Spec Delta

## ADDED Requirements

### Requirement: Version reporting flag
When invoked with `-v` or `--version` (case-insensitive), `nm3u8dl.bat` SHALL display the versions of `N_m3u8DL-RE` and `ffmpeg` without entering interactive mode, starting a download, or pausing, and SHALL exit with code 0.

#### Scenario: Version flag displays dependency tool versions when available
- **WHEN** the user runs `nm3u8dl.bat -v` (or `--version`) and both `N_m3u8DL-RE` and `ffmpeg` are available
- **THEN** the wrapper prints the first non-empty line returned by `N_m3u8DL-RE --version` and only the first non-empty line returned by `ffmpeg -version` (omitting subsequent build-configuration lines), does not prompt for input or start a download, does not pause, and exits with code 0

#### Scenario: Version flag resolves executables from script directory including paths with spaces
- **WHEN** the user runs `nm3u8dl.bat --version` from a script directory whose path contains spaces and `N_m3u8DL-RE.exe` and `ffmpeg.exe` exist in that directory while absent from `PATH`
- **THEN** the wrapper resolves both executables from the script directory, prints both versions cleanly, and exits with code 0

#### Scenario: Version flag reports missing dependencies without failing
- **WHEN** the user runs `nm3u8dl.bat -v` and `N_m3u8DL-RE`, `ffmpeg`, or both are neither in the script directory nor on `PATH`
- **THEN** the wrapper displays `未找到` for each missing executable while still printing the version of any available executable, does not pause, and exits with code 0

#### Scenario: Version flag handles unreadable or empty tool version output
- **WHEN** the user runs `nm3u8dl.bat --version` and a located `N_m3u8DL-RE` or `ffmpeg` executable produces no stdout version line
- **THEN** the wrapper displays `無法取得版本` for that tool while still printing the other tool entry, does not pause, and exits with code 0

## MODIFIED Requirements

### Requirement: Command-line help and non-flag argument rejection
When invoked with a help flag (`/?`, `-h`, or `--help`), `nm3u8dl.bat` SHALL display interactive-only usage instructions without invoking `N_m3u8DL-RE` and exit with code 0; when invoked with any non-flag argument (such as a positional URL, save name, or value following `-d`/`-r`), `nm3u8dl.bat` SHALL reject it with an error message guiding the user to interactive mode, display usage instructions, avoid invoking `N_m3u8DL-RE`, and exit with a non-zero exit code without pausing.

#### Scenario: Help flag displays usage and exits cleanly
- **WHEN** the user runs `nm3u8dl.bat --help` (or `/?` or `-h`)
- **THEN** the wrapper prints only interactive usage, supported flags (`-d`/`--dir`/`--save-dir`, `-r`/`--referer`, `-a`/`--all`, `-v`/`--version`), defaults, and flag-only examples without any positional syntax or flag-value examples (such as `<url>`, `<save-name>`, `-d "E:\Videos"`, or `-r "https://..."`), does not invoke `N_m3u8DL-RE`, does not pause, and exits with code 0

#### Scenario: Positional or flag-value argument is rejected
- **WHEN** the user runs `nm3u8dl.bat "https://fc2stream.tv/stream/master.m3u8"`, `nm3u8dl.bat -d "E:\Videos"`, or `nm3u8dl.bat -r "https://custom.site/"`
- **THEN** the wrapper prints an error message stating that direct command-line values/positional arguments are not supported and instructing the user to enter values interactively, displays usage instructions, does not invoke `N_m3u8DL-RE`, does not pause, and exits with a non-zero exit code
