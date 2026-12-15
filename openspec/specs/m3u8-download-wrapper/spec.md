# m3u8-download-wrapper Specification

## Purpose

Provides a Windows batch wrapper (`nm3u8dl.bat`) for `N_m3u8DL-RE` that parameterizes stream URL, output filename, save directory, and Referer URL via positional CLI arguments or interactive prompts while applying fixed defaults for optional values.

## Requirements

### Requirement: Positional argument execution with defaults
The wrapper SHALL accept positional command-line arguments in the order `<url>`, `<save-name>`, optional `<save-dir>`, and optional `<referer>`, applying default values `D:\` for `<save-dir>` and `https://fc2stream.tv/` for `<referer>` when omitted or empty, and SHALL invoke `N_m3u8DL-RE` with `--save-dir`, `--save-name`, `--header`, and `--del-after-done`.

#### Scenario: Invoke with required arguments only
- **WHEN** the user runs `nm3u8dl.bat "https://fc2stream.tv/stream/master.m3u8" "tldc-069"`
- **THEN** the wrapper invokes `N_m3u8DL-RE` with URL `https://fc2stream.tv/stream/master.m3u8`, `--save-dir` set to `D:\`, `--save-name` set to `tldc-069`, `--header` set to `Referer: https://fc2stream.tv/`, and `--del-after-done`

#### Scenario: Invoke with all four positional arguments
- **WHEN** the user runs `nm3u8dl.bat "https://example.com/live/master.m3u8" "clip-01" "E:\Downloads" "https://example.com/"`
- **THEN** the wrapper invokes `N_m3u8DL-RE` with URL `https://example.com/live/master.m3u8`, `--save-dir` set to `E:\Downloads`, `--save-name` set to `clip-01`, `--header` set to `Referer: https://example.com/`, and `--del-after-done`

#### Scenario: Invoke with custom save directory and default referer
- **WHEN** the user runs `nm3u8dl.bat "https://example.com/master.m3u8" "clip-02" "E:\Videos"`
- **THEN** the wrapper invokes `N_m3u8DL-RE` with `--save-dir` set to `E:\Videos` and `--header` set to `Referer: https://fc2stream.tv/`

#### Scenario: Invoke with empty save directory placeholder and custom referer
- **WHEN** the user runs `nm3u8dl.bat "https://example.com/master.m3u8" "clip-03" "" "https://custom.site/"`
- **THEN** the wrapper applies the default `--save-dir` value `D:\` and passes `--header` set to `Referer: https://custom.site/`

### Requirement: Referer header formatting
The wrapper SHALL accept a Referer URL as the fourth parameter (or interactive input) and SHALL automatically prepend `Referer: ` when constructing the `--header` value passed to `N_m3u8DL-RE`.

#### Scenario: Default referer URL is formatted as HTTP header
- **WHEN** no custom referer is supplied
- **THEN** `N_m3u8DL-RE` receives `--header` with the value `Referer: https://fc2stream.tv/`

#### Scenario: Custom referer URL is formatted as HTTP header
- **WHEN** the user supplies `https://another.example/watch` as the referer parameter
- **THEN** `N_m3u8DL-RE` receives `--header` with the value `Referer: https://another.example/watch`

### Requirement: Interactive prompt mode when invoked without arguments
When invoked with no positional arguments (with or without optional flags), the wrapper SHALL enter interactive mode, always prompting the user for `<url>` (required) and `<save-name>` (required), prompting for `<save-dir>` (default `D:\`) or `<referer>` (default `https://fc2stream.tv/`) only when requested by optional flags without a direct value, and SHALL exit directly without pausing.

#### Scenario: Interactive run using default optional values
- **WHEN** the user runs `nm3u8dl` with no arguments and enters a stream URL and save name
- **THEN** the wrapper does not prompt for save directory or Referer, invokes `N_m3u8DL-RE` using the entered URL and save name with defaults `D:\` and `Referer: https://fc2stream.tv/`, and exits without pausing

#### Scenario: Interactive run overriding optional values
- **WHEN** the user runs `nm3u8dl -a` (or `-d -r`) and enters custom values for URL, save name, save directory, and referer URL
- **THEN** the wrapper invokes `N_m3u8DL-RE` with all four user-entered values and exits without pausing

#### Scenario: Interactive run pressing Enter on flagged optional prompt uses default
- **WHEN** the user runs `nm3u8dl -d -r`, enters a stream URL and save name, and presses Enter for both the save directory and Referer prompts
- **THEN** the wrapper invokes `N_m3u8DL-RE` using defaults `D:\` and `Referer: https://fc2stream.tv/`, and exits without pausing

#### Scenario: Interactive run with missing required input
- **WHEN** the user runs `nm3u8dl` with no arguments and leaves either the URL or save name prompt empty
- **THEN** the wrapper displays an error message, does not invoke `N_m3u8DL-RE`, does not pause, and exits with a non-zero exit code

### Requirement: Command-line argument validation and usage help
When invoked with a help flag (`/?`, `-h`, or `--help`) or with missing required positional arguments in CLI mode, the wrapper SHALL display usage instructions without invoking `N_m3u8DL-RE` and SHALL exit without pausing.

#### Scenario: Help flag displays usage and exits cleanly
- **WHEN** the user runs `nm3u8dl.bat --help` (or `/?` or `-h`)
- **THEN** the wrapper prints argument syntax, defaults, and examples, does not invoke `N_m3u8DL-RE`, does not pause, and exits with code 0

#### Scenario: Missing required save-name in CLI mode
- **WHEN** the user runs `nm3u8dl.bat "https://fc2stream.tv/stream/master.m3u8"` without a second argument
- **THEN** the wrapper prints an error message and usage instructions, does not invoke `N_m3u8DL-RE`, does not pause, and exits with a non-zero exit code

### Requirement: Safe Windows argument quoting and trailing backslash handling
The wrapper SHALL preserve argument boundaries and values across both CMD and PowerShell when inputs contain spaces, URL characters (`&`, `?`, `=`, `,`, `;`, `!`, `%`), or save directory paths ending with a trailing backslash (such as `D:\`).

#### Scenario: Drive root save directory with trailing backslash
- **WHEN** the save directory is `D:\` (either by default or explicit argument)
- **THEN** `N_m3u8DL-RE` receives `D:\` as the `--save-dir` argument and separately receives `--save-name`, `--header`, and `--del-after-done` without quote-escaping corruption

#### Scenario: Spaces in save directory and save name
- **WHEN** the user provides `"D:\My Videos\"` as save directory and `"video part 1"` as save name
- **THEN** `N_m3u8DL-RE` receives `D:\My Videos\` for `--save-dir` and `video part 1` for `--save-name` as intact single arguments

#### Scenario: Stream URL containing special query characters
- **WHEN** the user provides a quoted URL containing `?`, `&`, `=`, `,`, `;`, `!`, or `%` (e.g. `"https://example.com/a_,n,.m3u8?token=1&sig=ab!c&x=%20"`) in CMD or PowerShell
- **THEN** `N_m3u8DL-RE` receives the exact unmodified URL string

#### Scenario: Batch wrapper preserves unquoted equals, commas, and semicolons
- **WHEN** `nm3u8dl.bat` receives an argument string where outer quotes were stripped around a URL containing `=`, `,`, or `;` without `&` (e.g. `nm3u8dl.bat https://example.com/x_,n,/master.m3u8?token=abc-123;v=1 START-690`)
- **THEN** `nm3u8dl.bat` parses arguments by whitespace and double quotes rather than batch delimiter characters so `N_m3u8DL-RE` receives the complete unmodified URL and `START-690` as `--save-name`

### Requirement: Executable resolution and exit code propagation
The wrapper SHALL locate `N_m3u8DL-RE` in the wrapper's own directory or on the system `PATH`, report a clear error if not found, and propagate `N_m3u8DL-RE`'s exit code to the caller.

#### Scenario: Successful download propagates exit code zero
- **WHEN** `N_m3u8DL-RE` is found and completes with exit code 0
- **THEN** the wrapper exits with code 0

#### Scenario: Failed download propagates non-zero exit code
- **WHEN** `N_m3u8DL-RE` is found and exits with a non-zero exit code (for example, 1)
- **THEN** the wrapper exits with the same non-zero exit code

#### Scenario: Missing executable reports error
- **WHEN** `N_m3u8DL-RE` is neither in the script directory nor in the system `PATH`
- **THEN** the wrapper displays an error message stating that `N_m3u8DL-RE` was not found and exits with a non-zero exit code

### Requirement: PowerShell native wrapper parity
The repository SHALL provide a sibling PowerShell script (`nm3u8dl.ps1`) alongside `nm3u8dl.bat` so invoking `nm3u8dl` from PowerShell resolves to `nm3u8dl.ps1` without routing through `cmd.exe`, maintaining full behavior parity with `nm3u8dl.bat` across interactive prompts, optional flags, positional arguments, defaults, Referer formatting, help flags, executable resolution, and exit code propagation.

#### Scenario: PowerShell invokes nm3u8dl with complex URL containing commas, equals, and ampersands
- **WHEN** the user runs `nm3u8dl "https://cdn.example/engine/hls2-c/tp2nc6b6szfd_,n,.urlset/master.m3u8?t=abc_1&s=1797262330&node=DSlNCfgK/0a13e5=&q=n" "MOND-002"` in PowerShell with the repository directory on `PATH`
- **THEN** PowerShell resolves `nm3u8dl` to `nm3u8dl.ps1` and `N_m3u8DL-RE` receives the exact unmodified URL, `--save-dir` set to `D:\`, `--save-name` set to `MOND-002`, `--header` set to `Referer: https://fc2stream.tv/`, and `--del-after-done` without triggering `cmd.exe` command splitting

#### Scenario: PowerShell invokes nm3u8dl with empty save-directory placeholder and custom referer
- **WHEN** the user runs `nm3u8dl "https://example.com/master.m3u8?token=1&b=2" "clip-03" "" "https://custom.site/"` in PowerShell
- **THEN** `nm3u8dl.ps1` applies the default `--save-dir` value `D:\` and passes `--header` set to `Referer: https://custom.site/`

#### Scenario: PowerShell invokes nm3u8dl with help flags
- **WHEN** the user runs `nm3u8dl -h`, `nm3u8dl --help`, or `nm3u8dl /?` in PowerShell
- **THEN** `nm3u8dl.ps1` prints usage instructions without invoking `N_m3u8DL-RE`, does not pause, and exits with code 0

#### Scenario: PowerShell propagates exit code
- **WHEN** `nm3u8dl.ps1` runs `N_m3u8DL-RE` and `N_m3u8DL-RE` exits with a non-zero exit code (for example, 42)
- **THEN** `nm3u8dl.ps1` exits with exit code 42

### Requirement: Optional flags for interactive prompting and direct overrides
Both `nm3u8dl.ps1` and `nm3u8dl.bat` SHALL support optional flags `-d`/`--dir`/`--save-dir`, `-r`/`--referer`, and `-a`/`--all` to control whether optional `<save-dir>` and `<referer>` fields are prompted interactively or overridden directly with a supplied value, and SHALL reject unrecognized flags with a usage error and non-zero exit code.

#### Scenario: Flag without value enables interactive prompt for save directory only
- **WHEN** the user runs `nm3u8dl -d` (or `--dir` / `--save-dir`), enters a stream URL, a save name, and a custom save directory `E:\Videos`
- **THEN** the wrapper prompts for URL, save name, and save directory without prompting for Referer, and invokes `N_m3u8DL-RE` with `--save-dir` set to `E:\Videos` and `--header` set to `Referer: https://fc2stream.tv/`

#### Scenario: Flag without value enables interactive prompt for referer only
- **WHEN** the user runs `nm3u8dl -r` (or `--referer`), enters a stream URL, a save name, and a custom Referer `https://custom.site/`
- **THEN** the wrapper prompts for URL, save name, and Referer without prompting for save directory, and invokes `N_m3u8DL-RE` with `--save-dir` set to `D:\` and `--header` set to `Referer: https://custom.site/`

#### Scenario: All flag prompts for both optional fields
- **WHEN** the user runs `nm3u8dl -a` (or `--all` or `-d -r`) and enters URL, save name, save directory `E:\Downloads`, and Referer `https://example.com/`
- **THEN** the wrapper prompts for all four fields and invokes `N_m3u8DL-RE` with `--save-dir` set to `E:\Downloads` and `--header` set to `Referer: https://example.com/`

#### Scenario: Flag with direct value overrides optional field without prompting for it
- **WHEN** the user runs `nm3u8dl -d "E:\Videos" -r` and enters a stream URL, a save name, and a Referer `https://custom.site/`
- **THEN** the wrapper does not prompt for save directory, prompts for URL, save name, and Referer, and invokes `N_m3u8DL-RE` with `--save-dir` set to `E:\Videos` and `--header` set to `Referer: https://custom.site/`

#### Scenario: Unrecognized flag exits with error
- **WHEN** the user runs `nm3u8dl --unknown`
- **THEN** the wrapper prints an error message and usage instructions, does not invoke `N_m3u8DL-RE`, does not pause, and exits with a non-zero exit code
