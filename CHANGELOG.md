## [Unreleased]

## [1.3.0] - 2026-12-27

This release fixes cases where Reviewer reported a failed, skipped or incomplete check as a pass.

### Upgrade notes

Some runs that passed with 1.2.0 will now fail. The
[upgrade guide](https://github.com/garrettdimon/reviewer/blob/main/docs/upgrading.md) lists every case and what to do.
Check these first:

- **A gem that's installed but isn't in your bundle:** its tool was skipped in a run of several tools. It now fails,
  and the tools after it don't run. Add the gem to your bundle, or set `skip_in_batch: true`.
- **ESLint, Stylelint or Biome settings written by `rvw init`:** add the `files:` commands from the guide. Without
  them, `fmt -f app.js` changes every file in the project.
- **A `.reviewer_history.yml` written by 1.2.0:** delete it and run your usual review. Otherwise the first `rvw failed`
  can check the whole project, and the first `fmt failed` can format it.
- **Scripts that use exit statuses:** an invalid `.reviewer.yml`, a missing one with `--json`, `-t` without a tag, and
  Git errors now exit 2.
- **Scripts that read text output:** the last lines changed. JSON has new fields, and none were removed.
- **Tools that ask questions or stop at a breakpoint:** they get no input when run through Reviewer.
- **`env` or `flags` values that need a shell, such as `$HOME`, `*.rb` or their own quotes:** the tool now gets them as
  written. Move them to `commands`.
- **`pstore` limited to 0.2 in your Gemfile:** raise it to 0.3. Otherwise Bundler stays on Reviewer 1.2.0.

### Added

- `required: true` for a tool: the run exits 3 when that tool isn't installed, or 1 when another tool fails.
- A result line at the end of every text run, such as `✓ 1 tool passed, 3 skipped (0.1s)`, after the reason each
  tool didn't run.
- In JSON, each tool's `reason` for not running, the `files` its command was given, and how to `install` it. The
  report's `request` repeats what was asked for.
- `Not a file:` for a `-f` path that is mistyped, deleted or has a line number, with `not_files` in JSON. These
  paths used to be ignored. They don't change the exit status.
- A warning for mistakes in `.reviewer.yml` that used to be ignored silently: a misspelled or misplaced setting, a
  name used twice, or a `map_to_tests` or `summary` it can't use. It gives the line and suggests the right name, with
  `warnings` in JSON. It doesn't change the exit status.
- `No matching test:` for a file under `app` or `lib` that `map_to_tests` finds no test for, with `without_tests` in
  JSON. It doesn't change the exit status.
- A suggested command when a file is given without `-f`.
- `--capabilities` says whether each tool is `required` and accepts files. `rvw doctor` marks required tools.
- A guide to using Reviewer in CI and with coding agents.
- Support for Ruby 4.1. Ruby 3.2 and newer still work.

### Fixed

- **Results:** a tool that fails without output stays failed. Only exit status 127 counts as not installed. A tool
  killed by a signal, or that can't start, fails.
- **`rvw failed`:** it passes only once everything that failed has passed. It stays within the files you asked for,
  unless one is gone or no longer matches, and reuses the seed that failed.
- **File selection:** Git keywords work from a subfolder and with quotes, backslashes or spaces in file names. Patterns
  such as `*.{js,ts}` match. Paths such as `./lib/user.rb` and `testing.rb` map to their tests, and tests in
  `test/lib` or `spec/lib` are found. A source file named like a test, such as `app/models/ab_test.rb`, runs its own
  test when it has one. `prepare` commands aren't given files.
- **`prepare` commands:** when one fails, the end of the run says that tool's results may be out of date, JSON has
  `failed_preparation`, and the next run tries it again. The failure used to be hidden for six hours. It doesn't
  change the exit status.
- **`env` and `flags` values:** every value reaches the tool as written, including each item in a list of `flags`. A
  character such as `|`, `;` or an apostrophe used to break the command, which could pass or report the tool as not
  installed, and a value such as `/test_\d+/` lost its backslash.
- **Tool selection:** tools run in the order they have in `.reviewer.yml`, also when names and tags are combined.
  `skip_in_batch: "false"`, with quotes, no longer turns a tool off, and neither do `"no"`, `"off"`, `n` and `0`.
- **Output:** a failure no longer clears the terminal. Errors from Rake, from missing tools and in `--format summary`
  are shown, and the last lines of long output aren't cut off.
- **Configuration errors:** a setting of the wrong kind exits 2, in place of a backtrace or a skipped tool. So do a
  tool named with a number and a file that isn't UTF-8. The error gives the line and an example that works, and lists
  every problem in the file. With `--json`, configuration and option errors are JSON.
- **Estimated times:** they use a command's last five runs. The first four used to be kept for good.
- **Crashes:** Ctrl-C ends a run with exit status 130 and no backtrace. Running one tool works without a terminal,
  such as in a sandbox. A `.reviewer_history.yml` that can't be read or saved gives a warning. `rvw failed`
  and `fmt failed` check it first and exit 2.
- **`rvw init`:** ESLint, Stylelint and Biome settings check or format only the files you ask for. RuboCop settings use
  `--autocorrect` in place of the deprecated option.
- **`rvw doctor`:** it no longer suggests a tool you already have under a name with hyphens, such as `bundle-audit`.

## [1.2.0] - 2026-09-24

### Added

- `branched` keyword: selects every file that differs from `origin/HEAD` since the current work split
  from it, including uncommitted and new files, so a whole branch can be reviewed before a pull
  request. It never substitutes another branch: when it can't compare against `origin/HEAD`, it
  stops with a usage error that names the fix or shows Git's message.

### Fixed

- Report tool failures normally when a tool prints non-ASCII text under a non-UTF-8 locale (such as
  `LC_ALL=C` or an unrecognized `LC_ALL`), or prints bytes that aren't valid UTF-8, instead of crashing
  with an encoding error. Captured output is read as UTF-8 and invalid bytes are replaced.
- Include files with non-ASCII names in `staged`, `unstaged`, `modified` and `untracked` runs. Git's
  escaped path names previously never matched the real files, so those files were silently skipped,
  and a non-UTF-8 locale could crash the run.
- Report a mistyped or unsupported option, such as `rvw --list`, as a usage error with exit status 2
  instead of crashing with a backtrace.
- Describe `modified` accurately in `--capabilities` and `--help`: it covers tracked files changed
  since the last commit and excludes untracked files.

## [1.1.1] - 2026-09-02

### Fixed

- Keep explicit and Git-derived file-scoped runs focused by skipping tools that cannot accept files,
  while preserving bare runs and failed retries; reject empty file options instead of running broadly.

## [1.1.0] - 2026-08-28

Reviewer 1.1 makes review outcomes more precise and dependable for people and automated consumers.
Every tool result now has an authoritative state, aggregate summaries account for every outcome, and
schema-versioned JSON exposes complete run details without requiring agents or integrations to parse
human-readable output or infer meaning from a success boolean.

File-scoped runs now select valid files for each tool independently and preserve failed-review
history across non-review runs. Structured Doctor reports make setup and diagnostics inspectable by
people and agents, while `rvw init` begins its transition toward explicit, project-owned
configuration.

### Upgrade notes
- Unknown positional and `-t` selectors now stop before running tools and exit 2. Check scripts that relied on an unknown selector falling through to a batch run.
- Reviewer now exits 0 for a successful review, 1 for a failed review, and 2 for an invocation error instead of forwarding a tool's exit status.
- Skipped results now report `state: "skipped"`, `success: false`, and null execution fields. Integrations should use `state` to interpret each result.
- `rvw init` remains available with its existing generation behavior for one deprecation cycle, but now prints a warning. Use `rvw doctor` to inspect project discoveries before creating or editing `.reviewer.yml`; existing configurations require no migration.

### Added
- Top-level tags and the `failed` keyword to the capabilities payload
- Schema-versioned JSON with authoritative result states, complete state totals, empty and error envelopes, and tool-provided `detail_summary` values
- Structured Doctor output for configuration findings, configured tools, project discoveries, environment checks, and summary totals
- Repository-relative and brace-alternative matching for `files.pattern`

### Changed
- Moved long-form guidance into version-controlled repository documentation; setup output and gem metadata now link to it
- Doctor separates configured tools from sourced project discoveries in human and JSON reports
- `rvw init` now prints a deprecation warning directing setup work through `rvw doctor`
- `rvw failed` preserves the last executed review across skipped tools, missing tools, formatting runs, and fail-fast tails; a successful retry clears the failure
- File targeting applies each tool's scope independently, supports mixed file types, filters nonexistent paths, and passes shell-sensitive filenames without interpretation
- Development dependencies are separated from optional dogfood tools; `bin/setup` enables the local dogfood bundle group

### Fixed
- `rvw init` generates a configuration instead of exiting with an `ArgumentError` backtrace
- Generated Reek configuration now distinguishes full-project and file-scoped review commands
- Generated Minitest configuration now executes every file in a scoped review
- Result summaries now total every state accurately and avoid claiming all-missing runs passed
- Recognized empty JSON requests now return a documented envelope instead of no output

## [1.0.0] - 2026-02-03

### Added
- Git-aware file targeting: `staged`, `unstaged`, `modified`, `untracked` keywords resolve files from git status and pass only relevant files to each tool
- `failed` keyword: re-run only tools that failed in the previous run, scoped to their failed files
- `--json` / `-j` flag for structured JSON output (CI, scripting, agent integration)
- `--raw` / `-r` flag to force passthrough output (bypasses capturing)
- `--format` flag with streaming, summary, and json modes
- `--capabilities` / `-c` flag for agent discovery (outputs JSON describing tools, keywords, scenarios)
- `skip_in_batch` config option: exclude tools from `rvw` while keeping them available via `rvw tool_name`
- `files.pattern` config: glob pattern to filter which files are passed to each tool
- `files.map_to_tests` config: map source files to test files (`minitest` or `rspec` conventions)
- `files.review` / `files.format` config: alternative commands when files are scoped
- First-run experience: interactive setup when no `.reviewer.yml` exists
- `rvw init` command: auto-detect tools from Gemfile.lock and generate `.reviewer.yml`
- `rvw doctor` command: diagnostics for configuration, tools, keywords, and environment
- Keyword resolution summary: preview which tools and files will run before execution
- Spell-check suggestions for mistyped keywords
- Auto-detection catalog: bundler-audit, rubocop, standard, reek, flog, flay, brakeman, fasterer, minitest, rspec, eslint, prettier, stylelint, typescript, biome
- Progress bar for captured output with timing estimates
- PTY-based streaming capture for failed file extraction from single-tool runs

### Fixed
- Console width returns default in piped/CI contexts instead of 0
- `rvw failed` no longer crashes on empty tag objects
- MIT license restored in LICENSE.txt
- `--help` and `--version` exit immediately instead of running tool suite
- Valid JSON emitted for early exits (no matching tools, no files)

### Changed
- **Ruby 3.2+ required** (supports 3.2, 3.3, 3.4, and 4.0)
- Architecture refactor: full dependency injection, no global state in business logic
- Output decomposed into domain formatters (Runner, Batch, Session, Doctor, Setup, Report)
- Session class owns run lifecycle; Reviewer module is pure wiring
- Context struct threads shared dependencies through the call stack
- Tool timing extracted to Tool::Timing collaborator with injected history
- Result interpretation separated from Runner execution (Result.from_runner)
- Tests no longer depend on global state or require reset between runs
- Redesigned output: compact `↳ command` format, `✓ ~Xs` checkmark summaries
- ANSI color output guarded for TTY (clean output in CI and pipes)
- README rewritten with installation, usage, configuration, and workflow documentation
- `disabled` config key deprecated in favor of `skip_in_batch`

## [0.1.4] - 2021-07-08

On the surface, this release doesn't change much or provide drastically new functionality, but it begins to lay the foundation for something that could evolve in the long-term.

- Mostly refactoring to support the long-term vision
- Add Reek to dev dependencies
- Enable Inch in the default commands
- Reduce external dependencies
- Broaden official support Ruby 2.5.9, 2.6.8, 2.7.4, and 3.0.2
- Add more robust GitHub Actions integration
- Add Code Coverage via SimpleCov and set the bar at 100%
- Begin to expand documentation coverage
- Improve UX of results, timing, output, and error recovery guidance

## [0.1.3] - 2021-07-07

The most significant update to how the core commands work and how the command-line arguments are handled. Most of the overall structure is starting to feel stable enough to begin documenting and adding comments.

- Commands are now `rvw` and `fmt`
- Adds command-line arguments support
- Adds support for specifying tags via the command-line
- Adds support for specifying files via the command-line
- Adds support for handling keywords via the command-line
- Improved configuration and loading
- Adds Tools class for more convenient filtering of tools based on arguments
- Begins the process of adding documentation comments

## [0.1.2] - 2021-05-04

The bare minimum works now, but it's not quite there for day-to-day use. It works well enough that it's being used to review this project, but there's much more to do.

- Add Runner to wrap individual commands
- Add benchmark/timing to Runner
- Extract Logging to a dedicated class
- Intelligently handle non-zero exit statuses

## [0.1.1] - 2021-04-17

It doesn't work just yet, but it's filling out. Primarily, this enables it to parse the configuration file and turn each tool's settings into a runnable command string for install, prepare, review, and format.

- Added Configuration Management
- Added command-line framework with option parsing
- Created configuration loading bits
- Built pieces to generate complete command strings

## [0.1.0] - 2021-04-16

- Initial release
