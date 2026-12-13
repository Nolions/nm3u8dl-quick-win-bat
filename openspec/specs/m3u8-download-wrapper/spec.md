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
When invoked with no command-line arguments, the wrapper SHALL enter interactive mode, prompting the user for `<url>` (required), `<save-name>` (required), `<save-dir>` (optional, default `D:\`), and `<referer>` (optional, default `https://fc2stream.tv/`), and SHALL pause before exiting.

#### Scenario: Interactive run using default optional values
- **WHEN** the user runs `nm3u8dl.bat` with no arguments, enters a stream URL and save name, and presses Enter for both save directory and referer prompts
- **THEN** the wrapper invokes `N_m3u8DL-RE` using the entered URL and save name with defaults `D:\` and `Referer: https://fc2stream.tv/`, and pauses before exiting

#### Scenario: Interactive run overriding optional values
- **WHEN** the user runs `nm3u8dl.bat` with no arguments and enters custom values for URL, save name, save directory, and referer URL
- **THEN** the wrapper invokes `N_m3u8DL-RE` with all four user-entered values and pauses before exiting

#### Scenario: Interactive run with missing required input
- **WHEN** the user runs `nm3u8dl.bat` with no arguments and leaves either the URL or save name prompt empty
- **THEN** the wrapper displays an error message, does not invoke `N_m3u8DL-RE`, pauses before exiting, and exits with a non-zero exit code

### Requirement: Command-line argument validation and usage help
When invoked with a help flag (`/?`, `-h`, or `--help`) or with missing required positional arguments in CLI mode, the wrapper SHALL display usage instructions without invoking `N_m3u8DL-RE` and SHALL exit without pausing.

#### Scenario: Help flag displays usage and exits cleanly
- **WHEN** the user runs `nm3u8dl.bat --help` (or `/?` or `-h`)
- **THEN** the wrapper prints argument syntax, defaults, and examples, does not invoke `N_m3u8DL-RE`, does not pause, and exits with code 0

#### Scenario: Missing required save-name in CLI mode
- **WHEN** the user runs `nm3u8dl.bat "https://fc2stream.tv/stream/master.m3u8"` without a second argument
- **THEN** the wrapper prints an error message and usage instructions, does not invoke `N_m3u8DL-RE`, does not pause, and exits with a non-zero exit code

### Requirement: Safe Windows argument quoting and trailing backslash handling
The wrapper SHALL preserve argument boundaries and values when inputs contain spaces, URL query characters (`&`, `?`, `=`, `!`), or save directory paths ending with a trailing backslash (such as `D:\`).

#### Scenario: Drive root save directory with trailing backslash
- **WHEN** the save directory is `D:\` (either by default or explicit argument)
- **THEN** `N_m3u8DL-RE` receives `D:\` as the `--save-dir` argument and separately receives `--save-name`, `--header`, and `--del-after-done` without quote-escaping corruption

#### Scenario: Spaces in save directory and save name
- **WHEN** the user provides `"D:\My Videos\"` as save directory and `"video part 1"` as save name
- **THEN** `N_m3u8DL-RE` receives `D:\My Videos\` for `--save-dir` and `video part 1` for `--save-name` as intact single arguments

#### Scenario: Stream URL containing special query characters
- **WHEN** the user provides a quoted URL containing `?`, `&`, `=`, or `!` (e.g. `"https://example.com/a.m3u8?token=1&sig=ab!c"`)
- **THEN** `N_m3u8DL-RE` receives the exact unmodified URL string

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
