## [Unreleased]

### Upgrade notes

- Some runs that used to exit 0 now exit 1, because the result they reported wasn't true. A silent
  failure that passes when run again exits 1.
- A gem that's on the machine but not in the bundle now fails the run, as it already did when
  running one tool in the terminal. Add it to the bundle, or set `skip_in_batch: true` for the tool.
  RubyGems exits 1 for it, so a review whose `max_exit_status` is 1 or more still passes.

### Fixed

- Keep a failed tool failed when it printed nothing. A batch used to run it a second time to show its
  output, and the second result replaced the first, so a check that failed and then passed exited 0.
- Report a tool as not installed only when its exit status is 127, as documented. With `--json`,
  `--format summary` or several tools, one whose errors included "can't find executable" was reported
  that way too, even if it had run other checks and failed.
- Report a tool killed by a signal as failed, with the signal's number plus 128 as its exit status,
  instead of crashing.
- Report a command that exists but can't be started as failed, with exit status 126, instead of
  crashing. A `prepare` command that exists but can't be started fails its tool the same way. JSON
  then gives it as the tool's `command`.
- Fail a review that was killed or couldn't be started even when `max_exit_status` is higher, since the
  status isn't the tool's own.
- Show why Rake aborted when the reason is an error in Rake itself, or when nothing was printed to
  standard output. Both used to be removed, along with anything printed after Rake's report.
- Keep what a missing tool printed, in text and in the `stdout` and `stderr` of its JSON result. A
  script that failed and then called an absent command used to lose its output.
- Show errors that a failed tool wrote to standard error in `--format summary`.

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
