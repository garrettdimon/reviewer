## [Unreleased]

### Upgrade notes

Some runs that used to pass will now fail. The problem was already there, but Reviewer hid it. As with any
failure, the tools after it don't run.

- **A tool fails without printing anything:** a text run of several tools now exits 1. Reviewer used to
  run the tool again and keep the second result. Add `--raw` to see anything it only prints to a
  terminal.
- **A gem is installed but isn't in your bundle:** its tool now fails in every kind of run, as it
  already did when running one tool in the terminal. Add the gem to your bundle, enable its group, or
  set `skip_in_batch: true` to run the tool only when you name it. If the tool's `max_exit_status` is 1
  or more, it passes, because RubyGems exits 1 for this error.
- **A tool's `prepare` command isn't allowed to start:** the tool now fails without running its review.
  Reviewer could ignore this and run the review anyway. Make the script executable.
- **`.reviewer.yml` is invalid, or is missing when you use `--json`:** Reviewer now exits 2. A
  missing file used to exit 0. So could an invalid one, such as when a tool's `review` command was blank
  or the mistake was in a tool that didn't run.
- **`-t` is given without a tag:** Reviewer now exits 2. It used to ignore the `-t`, so `rvw -t` ran every tool.
- **Git can't list your files:** `staged`, `unstaged`, `modified` and `untracked` now exit 2 before any
  tool runs. Reviewer used to continue with whatever files were left, or review nothing and exit 0. This
  includes running outside a repository, and `modified` before the first commit.
- **A tool already has a `required` key:** it's now a setting, and must be `true` or `false`. Reviewer
  used to ignore it.
- **`.reviewer_history.yml` can't be read or saved:** `rvw failed` and `fmt failed` now exit 2. The error says how
  to fix it.
- **`rvw failed` passed while something else was still failing:** it now checks everything that failed, so it can
  exit 1 where it used to exit 0, and a retry that passes can take longer.
- **Files were skipped by mistake:** a pattern such as `*.{js,ts}`, a path such as `./lib/user.rb` with
  `map_to_tests`, and Git selectors in a subfolder now reach the files they should, so those checks can fail.
- **You have a `.reviewer_history.yml` from an earlier version:** it doesn't say which files each review checked, so
  the first `rvw failed` can check the whole project, and the first `fmt failed` can format it. Delete the file
  and run `rvw` first to avoid that.
- **Your Gemfile keeps `pstore` at 0.2:** Reviewer now needs pstore 0.3, and `bundle update reviewer` updates both.
  With that limit, Bundler stays on Reviewer 1.2.0 without an error, so raise the limit first.
- **A tool asks a question or stops at a breakpoint:** it now gets no answer and ends. Running one tool used to
  hang there. Run it with its own command when you need to type, and remove `debugger` lines first: without
  input, Ruby's debugger can end a script early with exit status 0, which counts as a pass. `npx` installs a
  missing package without asking, as it already did when running several tools; use `npx --no-install` to
  prevent that.

Settings that `rvw init` wrote for ESLint, Stylelint or Biome need an edit, because `fmt -f app.js` changed
every file in the project and not only `app.js`. Add the tool's two lines under its `files:` in
`.reviewer.yml`, with the package runner you use:

```yaml
eslint:
  files:
    review: npx eslint
    format: npx eslint --fix
stylelint:
  files:
    review: npx stylelint
    format: npx stylelint --fix
biome:
  files:
    review: npx @biomejs/biome check
    format: npx @biomejs/biome check --fix
```

Also check anything that reads Reviewer's output:

- **Review JSON has new fields.** Nothing was removed or renamed, and `schema_version` is still 1.
- **Text output ends differently.** Scripts that search it for `All passed`, `seconds`,
  `Skipped (no matching files)`, `stopped after failure` or `not_run` need updating, or can use `--json`.

### Added

- **Required tools:** with `required: true`, a run fails when that tool is selected but isn't installed.
  The other tools still run, and the exit status is 3 unless one of them fails. It's off by default. A
  gem that's installed but isn't in your bundle doesn't count as not installed; see the upgrade notes.
- **A result at the end of every text run:** such as `✓ 1 passed, 3 skipped (0.1s)`, after an
  explanation of any tools that didn't run. `✓` appears only when a tool ran. When tools were skipped because
  they check the whole project, `rvw` shows the command to run them.
- **More detail in review JSON:** each tool gets a `reason` when it didn't run, the `files` its command
  was given, and how to `install` it when it's missing. The report's `request` has the selectors and
  files that were asked for.
- **Help with file paths:** when an existing file is given without `-f`, the error shows the command that
  was meant, in text and in the JSON error's `hint`. `--capabilities` says which tools accept files,
  with `accepts_files`.
- **Paths that aren't files are named:** when a path given with `-f` is mistyped, deleted, a folder no tool was
  given, or has a line number such as `test/a_test.rb:10`, the run says `Not a file:` before its result, and JSON
  lists it in the request's `not_files`. The other files are still checked, and the exit status doesn't change. Such a
  path used to be ignored without a word.
- **Required tools are marked:** `rvw doctor` says which tools are `required`, and its JSON and `--capabilities`
  include `required` for every tool.
- **A guide for CI and coding agents:** how to keep Reviewer's exit status, what a passing run doesn't
  prove, and a script that fails unless specific checks passed.

### Fixed

**Wrong results**

- A tool that fails without printing anything stays failed, and is no longer run a second time.
- A tool is reported as not installed only when its command exits 127. Tools that ran and failed could
  be reported that way if their errors included "can't find executable".
- The ESLint, Stylelint and Biome settings from `rvw init` review and format only the files you ask for.
- When Git can't list the files, the run stops before any tool starts, and shows Git's own advice when
  Git doesn't trust the repository.
- `rvw failed` passes only once everything that failed has passed. It used to check only the files named in the
  output, and to forget a failure when any later run of the tool passed.
- `rvw failed` reruns every tool that failed, including tools with identical settings. It used to run only one of
  those.
- Tools always run in the order they have in `.reviewer.yml`. Named tools used to run before tagged ones.
- After a review limited with `-f` fails, `rvw failed` and `fmt failed` stay within those files. When the output
  named none, as with a Minitest failure, both used to cover the whole project.
- When two runs overlap, one that began earlier and passes last no longer clears the newer run's failure.
- `rvw failed` uses the seed that failed. Running `fmt`, or a pass, used to replace it.
- `.reviewer_history.yml` accepts only plain values on every Ruby version. One that holds anything else is
  reported as unreadable.
- A save that's cut short, such as by a full disk, no longer mixes old and new results in
  `.reviewer_history.yml`.
- With `map_to_tests`, a source file typed as `./lib/user.rb` or with its full path maps to its test. It used
  to be skipped, so the run could pass without checking anything. Path patterns also match when the project is
  reached through a symbolic link.
- `skip_in_batch: "false"`, with quotes, no longer turns a tool off.
- When a tag matches only tools with `skip_in_batch: true`, the message gives the command that runs them, such as
  `rvw bundle-audit`. It used to say that no tools matched. The run still does nothing and exits 0.
- `rvw doctor` no longer suggests a tool you've already configured under a name such as `bundle-audit`, where its
  own list has `bundle_audit`.
- A `prepare` command is no longer given the files you ask for, which could change what a command such as
  `yarn install` does.
- When a `prepare` command removes every file you asked for, the tool still gets only those files. `fmt -f` could
  format the whole project instead.
- Braces work in a `files.pattern` without a slash, such as `*.{js,ts}`. No file could match one.
- From a subfolder, `staged`, `unstaged`, `modified` and `branched` list only that folder's files, with the
  right paths. They used paths from the repository's root, so files were skipped, or a different file with the same
  name was checked.
- Those keywords and `untracked` also find files whose names contain quotes, backslashes or leading spaces, and
  give a name that starts with `-` as `./-name`.

**Crashes**

- Running one tool, or using `--raw`, works when no terminal is available, such as in a sandbox that
  doesn't allow one.
- A tool killed by a signal is reported as failed. Its `exit_status` is 128 plus the signal's number.
- A command that exists but can't be started, such as a script that isn't executable, is reported as
  failed, and its `exit_status` is 126. The same goes for a tool's `prepare` command, which JSON then shows as
  the tool's `command`.
- Neither can pass because of a high `max_exit_status`, since the status isn't the tool's own. The
  exception is a command that runs several others, such as `a && b`, when one of those is killed.
- Blank `env`, `flags`, `links` and `tags` settings are accepted, and so are `tags` written as one word or
  mixed with numbers.
- Non-ASCII file names work in `-f` with `--json` under a locale such as `LC_ALL=C`.
- Stopping a run with Ctrl-C no longer prints a backtrace. It ends with `Interrupted` and exit status 130.
- A `flag`, `separator` or `pattern` under `files` that isn't text, such as a list of patterns, is explained and
  exits 2. For several patterns, use braces, such as `*.{js,ts}`.
- The same goes for a `format`, `prepare` or `install` command and `files.map_to_tests` that isn't text. A number
  works as a `summary.label`.
- `rvw doctor` works when a tool's `files` setting is blank.
- A blank `format` or `prepare` command counts as none. `fmt -f` used to run the requested file itself.
- A blank `files.review` or `files.format` is explained and exits 2. The requested file itself used to be run as
  the command.
- A `.reviewer_history.yml` that can't be read or saved no longer stops a run. The run keeps its result and
  warns, and only `rvw failed` and `fmt failed` stop, because a failure could be missing from it.

**Missing output**

- When a tool fails, nothing on the screen is erased. The terminal used to be cleared first, which removed the
  results of the tools that passed and everything you could scroll back to.
- On macOS, paging through one tool's long output, as with `rvw tests | less`, no longer cuts off the last
  lines.
- On Linux, running one tool no longer drops its last line when that line doesn't end with a line break.
- `--format summary` shows what a failed tool wrote to standard error.
- A tool reported as not installed keeps anything its command printed, in text and JSON.
- Rake's own errors are shown, such as a task that doesn't exist, along with anything printed after them.
- `fmt` says when no selected tool has a `format` command. It used to print a check mark.
- `rvw failed --json` says when there was no earlier run, as text already did.

**Configuration and usage errors**

- With `--json`, a missing or invalid `.reviewer.yml` and an unrecognized option return the documented
  JSON error report. They used to print setup instructions, a backtrace or plain text. The same goes
  for `--capabilities`.
- An invalid `.reviewer.yml` is explained in text instead of with a backtrace. A blank `review` command
  and a setting of the wrong kind, such as `files` that isn't a mapping, are invalid too.
- `--json` with `--raw` prints only JSON.

**Documentation**

- The RuboCop settings from `rvw init`, and the recipes, use `--autocorrect` in place of the name RuboCop has
  deprecated.
- The usage guide recommends `rvw branched` for pull requests. It recommended `rvw modified`, which leaves
  out committed work and new files.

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
