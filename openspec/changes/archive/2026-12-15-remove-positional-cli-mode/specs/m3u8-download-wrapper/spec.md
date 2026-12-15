# Spec Delta

## ADDED Requirements

### Requirement: Command-line help and non-flag argument rejection
When invoked with a help flag (`/?`, `-h`, or `--help`), `nm3u8dl.bat` SHALL display interactive-only usage instructions without invoking `N_m3u8DL-RE` and exit with code 0; when invoked with any non-flag argument (such as a positional URL, save name, or value following `-d`/`-r`), `nm3u8dl.bat` SHALL reject it with an error message guiding the user to interactive mode, display usage instructions, avoid invoking `N_m3u8DL-RE`, and exit with a non-zero exit code without pausing.

#### Scenario: Help flag displays usage and exits cleanly
- **WHEN** the user runs `nm3u8dl.bat --help` (or `/?` or `-h`)
- **THEN** the wrapper prints only interactive usage, supported boolean flags (`-d`/`--dir`/`--save-dir`, `-r`/`--referer`, `-a`/`--all`), defaults, and flag-only examples without any positional syntax or flag-value examples (such as `<url>`, `<save-name>`, `-d "E:\Videos"`, or `-r "https://..."`), does not invoke `N_m3u8DL-RE`, does not pause, and exits with code 0

#### Scenario: Positional or flag-value argument is rejected
- **WHEN** the user runs `nm3u8dl.bat "https://fc2stream.tv/stream/master.m3u8"`, `nm3u8dl.bat -d "E:\Videos"`, or `nm3u8dl.bat -r "https://custom.site/"`
- **THEN** the wrapper prints an error message stating that direct command-line values/positional arguments are not supported and instructing the user to enter values interactively, displays usage instructions, does not invoke `N_m3u8DL-RE`, does not pause, and exits with a non-zero exit code

### Requirement: Optional flags for interactive prompting
`nm3u8dl.bat` SHALL support boolean flags `-d`/`--dir`/`--save-dir`, `-r`/`--referer`, and `-a`/`--all` solely to opt into interactive prompts for optional `<save-dir>` and `<referer>` fields, and SHALL reject unrecognized flags with a usage error and non-zero exit code.

#### Scenario: Flag enables interactive prompt for save directory only
- **WHEN** the user runs `nm3u8dl -d` (or `--dir` / `--save-dir`) and enters a stream URL, a save name, and a custom save directory `E:\Videos`
- **THEN** the wrapper prompts for URL, save name, and save directory without prompting for Referer, and invokes `N_m3u8DL-RE` with `--save-dir` set to `E:\Videos` and `--header` set to `Referer: https://fc2stream.tv/`

#### Scenario: Flag enables interactive prompt for referer only
- **WHEN** the user runs `nm3u8dl -r` (or `--referer`) and enters a stream URL, a save name, and a custom Referer `https://custom.site/`
- **THEN** the wrapper prompts for URL, save name, and Referer without prompting for save directory, and invokes `N_m3u8DL-RE` with `--save-dir` set to `D:\` and `--header` set to `Referer: https://custom.site/`

#### Scenario: Combined or all flag prompts for both optional fields
- **WHEN** the user runs `nm3u8dl -d -r` (or `-r -d`, `-a`, `--all`) and enters URL, save name, save directory `E:\Downloads`, and Referer `https://example.com/`
- **THEN** the wrapper prompts for all four fields and invokes `N_m3u8DL-RE` with `--save-dir` set to `E:\Downloads` and `--header` set to `Referer: https://example.com/`

#### Scenario: Unrecognized flag exits with error
- **WHEN** the user runs `nm3u8dl --unknown`
- **THEN** the wrapper prints an error message and usage instructions, does not invoke `N_m3u8DL-RE`, does not pause, and exits with a non-zero exit code

## MODIFIED Requirements

### Requirement: Referer header formatting
The wrapper SHALL accept a Referer URL via interactive prompt (enabled by `-r`/`--referer` or `-a`/`--all`) and SHALL automatically prepend `Referer: ` when constructing the `--header` value passed to `N_m3u8DL-RE`.

#### Scenario: Default referer URL is formatted as HTTP header
- **WHEN** no custom referer is supplied
- **THEN** `N_m3u8DL-RE` receives `--header` with the value `Referer: https://fc2stream.tv/`

#### Scenario: Custom referer URL is formatted as HTTP header
- **WHEN** the user runs `nm3u8dl -r` and enters `https://another.example/watch` at the Referer prompt
- **THEN** `N_m3u8DL-RE` receives `--header` with the value `Referer: https://another.example/watch`

### Requirement: Interactive prompt mode when invoked without arguments
When invoked with no arguments or only supported prompt flags, `nm3u8dl.bat` SHALL enter interactive mode, always prompting the user for `<url>` (required) and `<save-name>` (required), prompting for `<save-dir>` (default `D:\`) or `<referer>` (default `https://fc2stream.tv/`) only when requested by flags, invoking `N_m3u8DL-RE` with `--save-dir`, `--save-name`, `--header`, and `--del-after-done`, and SHALL exit directly without pausing.

#### Scenario: Interactive run using default optional values
- **WHEN** the user runs `nm3u8dl` with no arguments and enters a stream URL and save name
- **THEN** the wrapper does not prompt for save directory or Referer, invokes `N_m3u8DL-RE` using the entered URL and save name with defaults `D:\`, `Referer: https://fc2stream.tv/`, and `--del-after-done`, and exits without pausing

#### Scenario: Interactive run overriding optional values
- **WHEN** the user runs `nm3u8dl -a` (or `-d -r`) and enters custom values for URL, save name, save directory, and referer URL
- **THEN** the wrapper invokes `N_m3u8DL-RE` with all four user-entered values and exits without pausing

#### Scenario: Interactive run pressing Enter on flagged optional prompt uses default
- **WHEN** the user runs `nm3u8dl -d -r`, enters a stream URL and save name, and presses Enter for both the save directory and Referer prompts
- **THEN** the wrapper invokes `N_m3u8DL-RE` using defaults `D:\` and `Referer: https://fc2stream.tv/`, and exits without pausing

#### Scenario: Interactive run with missing required input
- **WHEN** the user runs `nm3u8dl` with no arguments and leaves either the URL or save name prompt empty
- **THEN** the wrapper displays an error message, does not invoke `N_m3u8DL-RE`, does not pause, and exits with a non-zero exit code

### Requirement: Safe Windows argument quoting and trailing backslash handling
`nm3u8dl.bat` SHALL preserve argument boundaries and values when interactive inputs contain spaces, URL characters (`&`, `?`, `=`, `,`, `;`, `!`, `%`), or save directory paths ending with a trailing backslash (such as `D:\`).

#### Scenario: Drive root save directory with trailing backslash
- **WHEN** the save directory is `D:\` (either by default or entered at the `-d` prompt)
- **THEN** `N_m3u8DL-RE` receives `D:\` as the `--save-dir` argument and separately receives `--save-name`, `--header`, and `--del-after-done` without quote-escaping corruption

#### Scenario: Spaces in save directory and save name
- **WHEN** the user enters `"D:\My Videos\"` for save directory (via `-d`) and `"video part 1"` for save name
- **THEN** `N_m3u8DL-RE` receives `D:\My Videos\` for `--save-dir` and `video part 1` for `--save-name` as intact single arguments

#### Scenario: Stream URL containing special query characters
- **WHEN** the user enters a stream URL containing `?`, `&`, `=`, `,`, `;`, `!`, or `%` (e.g. `https://cdn.example/tp2nc6b6szfd_,n,.urlset/master.m3u8?t=1&sig=ab!c&node=abc=&x=%20`) at the interactive URL prompt
- **THEN** `N_m3u8DL-RE` receives the exact unmodified URL string

#### Scenario: Batch wrapper preserves unquoted equals, commas, and semicolons
- **WHEN** the user pastes an unquoted URL containing `=`, `,`, and `;` (e.g. `https://example.com/x_,n,/master.m3u8?token=abc-123;v=1`) at the interactive prompt
- **THEN** `nm3u8dl.bat` passes the complete unmodified URL to `N_m3u8DL-RE` without splitting on batch delimiter characters

## REMOVED Requirements

### Requirement: Positional argument execution with defaults
**Reason**: Passing stream URLs containing `&`, `,`, `=`, or `;` as positional command-line arguments is fragile across Windows shells and led to 404 errors and dual-script complexity.
**Migration**: Run `nm3u8dl` (optionally with `-d`, `-r`, or `-a` flags) and paste the stream URL and save name at the interactive prompts.

### Requirement: PowerShell native wrapper parity
**Reason**: Removing command-line URL/value arguments eliminates the need to bypass `cmd.exe` via a separate PowerShell shim (`nm3u8dl.ps1`) and avoids PowerShell ExecutionPolicy friction; `nm3u8dl.bat` interactive mode works reliably from both PowerShell and CMD.
**Migration**: Remove `nm3u8dl.ps1` and invoke `nm3u8dl` (which resolves to `nm3u8dl.bat` in both PowerShell and CMD) with boolean prompt flags only.

### Requirement: Command-line argument validation and usage help
**Reason**: Replaced by `Command-line help and non-flag argument rejection` because positional CLI mode and its missing-save-name validation no longer exist.
**Migration**: Help flags (`/?`, `-h`, `--help`) continue to work identically, while any non-flag argument is now rejected with guidance to use interactive mode.

### Requirement: Optional flags for interactive prompting and direct overrides
**Reason**: Replaced by `Optional flags for interactive prompting` because passing values directly on the command line (such as `-r "<url>"` or `-d "<dir>"`) is removed in favor of interactive prompts for all values.
**Migration**: Use `-d`, `-r`, `-d -r`, or `-a` without trailing values and enter the save directory or Referer when prompted.
