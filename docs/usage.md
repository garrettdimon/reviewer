# Usage

`rvw` reviews code; `fmt` runs configured formatting commands. Both commands use the tool keys,
tags, file keywords, and file options defined by the project.

## Inspect configuration and discoveries

Run Doctor to see validly configured tools, project discoveries, and environment checks:

```console
rvw doctor
```

The human report uses separate `Configured tools` and `Discoveries` sections. Configured entries show
their saved commands and `.reviewer.yml` location. Discoveries show each observed tool with the file,
directory, resolved gem, or direct package script that produced it. Doctor does not write configuration.

Use JSON when another program or agent will consume the report:

```console
rvw doctor --json
```

The JSON schema includes `configuration`, `configured_tools`, `discoveries`, `environment`, and a
count summary. Missing or invalid Reviewer configuration still produces a report and exits successfully;
unexpected internal failures retain a nonzero status. See the concrete outputs in
[Getting started](getting-started.md#inspect-the-project).

## Select tools

Run every tool not marked `skip_in_batch`:

```console
rvw
```

Run one tool by its `.reviewer.yml` key or run every enabled tool carrying a tag:

```console
rvw rubocop
rvw security
rvw -t security
```

Tool keys and tags may be combined. An unrecognized selector is a usage error and exits with status
`2`; Reviewer suggests a close match when one is available.

## Target files

Pass a comma-separated list once and let each tool apply its configured file syntax:

```console
rvw -f lib/reviewer.rb,test/reviewer_test.rb
```

File selectors resolve paths from Git:

| Keyword | Files |
|---|---|
| `staged` | Staged changes |
| `unstaged` | Unstaged changes |
| `modified` | Tracked files changed since the last commit (staged and unstaged); excludes untracked files |
| `untracked` | Untracked, non-ignored files |
| `branched` | Every file that differs from `origin/HEAD` since this work split from it, including uncommitted and new files |

In a subfolder that has its own `.reviewer.yml`, each keyword lists only that folder's files.

`branched` always compares against `origin/HEAD` and never substitutes another branch. When it
can't, it stops with a usage error rather than reviewing nothing:

- If `origin/HEAD` isn't set, run `git remote set-head origin --auto`.
- In a shallow clone, such as a default CI checkout, fetch the default branch with its history
  (for example, `fetch-depth: 0`).

If Git can't list the files for any selector, such as outside a repository, the run stops with a usage
error before any command runs, even when `-f` names other files.

`failed` selects tools with a failure that hasn't passed since. Reviewer remembers what each failure
checked, and it's over once a single run that covers all of it passes. When two runs overlap, a pass doesn't
clear a failure from a run that began after it. For example:

```console
rvw rubocop -f a.rb,b.rb   # Both have problems, and the output names only a.rb
rvw rubocop -f c.rb        # Passes, but doesn't clear the failure
rvw failed                 # Checks a.rb, and once that passes, a.rb and b.rb together
```

`rvw failed` starts with the files the failure's output named, so a retry that still fails is quick. It
checks the whole project when the failure did, when a file that failed is gone or no longer matches the
tool's pattern, and when the tool can't accept files. Skipped, missing, formatted, and not-run tools leave
the failure recorded.

When `rvw failed` exits 0, everything recorded as failed has passed, except when:

- You choose the files, as in `rvw failed staged` or `rvw failed -f app/a.rb`. Only those are checked.
- A failed tool isn't installed and isn't `required`. The last line counts it as missing.
- A failed tool was renamed or removed in `.reviewer.yml`.

Naming a tool too, as in `rvw rubocop failed`, also runs it when it has no failure recorded.

A passing full run clears every failure, even when the tool uses a different command for files.

`fmt failed` formats only what the latest failure was about: the files its output named or, if it named
none, the files it was asked to check. It skips a tool when those files are gone. After a full run that
named no files, it formats the whole project. Reviewer controls only the files it adds, so a `format`
command that names a folder still formats that folder unless `files.format` is set.

Selections compose:

```console
rvw rubocop staged
rvw -t ruby modified
rvw rubocop branched
rvw tests -f test/reviewer_test.rb
```

Explicit `-f`, `staged`, `unstaged`, `modified`, `untracked`, and `branched` requests skip tools
without a `files:` configuration instead of running their full-project command. Bare `rvw` remains
the full configured review.

A path given with `-f` that isn't a file, such as a mistyped name, a deleted file, or `test/a_test.rb:10`, doesn't
fail the run. The line before the result names it, as in `Not a file: test/a_test.rb:10`. A folder is named
too, unless a tool was given it. A deleted source file can still run its test.

With `map_to_tests`, a review also names each requested file under `app/` or `lib/` that has no test, as in
`No matching test: lib/user.rb`. Another test can still cover it, so this doesn't fail the run.
A source file named like a test, such as `app/models/ab_test.rb`, is never named: without a test, it runs itself.

The [configuration reference](configuration.md#file-targeting) describes filtering, file-scoped
commands, and Minitest/RSpec source-to-test mapping.

## Format

`fmt` accepts the same selectors and file targeting as `rvw`, but it runs only tools with a
`commands.format` entry:

```console
fmt
fmt rubocop staged
```

## Choose output

| Option | Output |
|---|---|
| Default | Streams a single tool; captures batches and reports any fail-fast tail |
| `--format summary` | One line for each tool that ran, then how the run ended |
| `-j`, `--json`, or `--format json` | Structured JSON for automation |
| `-r` or `--raw` | Direct passthrough output |

When a tool's [summary configuration](configuration.md#summary-details) matches its standard output,
its JSON result includes the project-defined display text as `detail_summary`. The key is absent
when no summary is available.

Use `rvw --capabilities` to print JSON describing configured tools, tags, keywords, and common
agent workflows without running review commands. Each tool says whether it's `required`, runs only when named
(`skip_in_batch`), and accepts files. `rvw doctor` marks the first two as well.

### How a run ends

Text output always ends with the result, after one line for each reason a tool didn't run. Tools that
aren't installed are listed first, with how to install them.

```text
Skipped, no matching files: Tests
Skipped, checks the whole project: Brakeman, Bundle Audit. To run: rvw brakeman bundle_audit
✓ 1 tool passed, 3 skipped (0.1s)
```

| Last line starts with | Meaning |
|---|---|
| `✓` | At least one tool ran, and none failed |
| `✗` | A tool failed, a required tool isn't installed, or the request was a usage error |
| `-` | No tools ran, which isn't an error |

Use [review JSON](#consume-review-json) for anything a program reads. The wording here can change.

## Consume review JSON

Review JSON uses `schema_version: 1`. Each tool has one authoritative `state`; its `success` value is
true only when that tool executed and passed. Top-level `success` remains the aggregate verdict, so
it can be true when every represented tool was skipped or missing.

State describes the terminal disposition Reviewer acts on. For executed failures, `exit_status`,
`stdout`, and `stderr` carry the tool or process diagnostics that caused that failure.

| Tool state | Meaning | Tool `success` | Exit effect |
|---|---|---:|---|
| `passed` | The command executed within its configured threshold | `true` | None |
| `failed` | The command executed outside its configured threshold | `false` | Exit `1` |
| `skipped` | The tool cannot accept the file scope, or no requested files matched | `false` | None |
| `missing` | The executable was unavailable | `false` | None, or exit `3` when the tool is `required` |
| `not_run` | An earlier tool failed and fail-fast stopped the batch | `false` | None |

This compact example shows the difference between tool and aggregate success:

```json
{
  "schema_version": 1,
  "success": true,
  "request": {
    "selectors": ["rubocop"],
    "files": ["README.md"]
  },
  "summary": {
    "total": 1,
    "passed": 0,
    "failed": 0,
    "skipped": 1,
    "missing": 0,
    "not_run": 0,
    "duration": 0
  },
  "tools": [
    {
      "tool": "rubocop",
      "name": "RuboCop",
      "command_type": "review",
      "command": null,
      "state": "skipped",
      "reason": "no_matching_files",
      "success": false,
      "exit_status": null,
      "duration": null,
      "stdout": null,
      "stderr": null,
      "skipped": true
    }
  ]
}
```

Every summary contains `total`, all five state counts, and `duration`; the state counts sum to
`total`. Fail-fast still stops execution, but later runnable tools remain visible as `not_run`.

| Envelope | Required top-level fields | Absent fields |
|---|---|---|
| Nonempty report | `schema_version`, `success`, `request`, `summary`, `tools` | `state`, `message`, `error` |
| Empty report | `schema_version`, `state: "empty"`, `success: true`, `message`, zero summary, `tools: []` | `request`, `error` |
| Usage error | `schema_version`, `state: "error"`, `error`, zero summary, `tools: []` | `success`, `request`, `message` |

`request` holds what was asked for: `selectors` lists the tools, tags, and keywords by name, and
`files` lists every requested path, including those a keyword such as `staged` selected. `not_files` appears
when a path given with `-f` isn't a file, such as a mistyped name, and lists each one that no tool was given.
`without_tests` lists each requested file under `app/` or `lib/` that no selected tool with `map_to_tests` finds a
test for. It leaves out a file named like a test, which runs itself when it has none.

`warnings` lists what Reviewer ignores in `.reviewer.yml`, such as a misspelled setting, with the same fields as
`error.problems`. It's also in `--capabilities` and in errors found
after the file was read, and absent when there's nothing to list.

A tool also includes these fields when they apply:

| Field | Meaning |
|---|---|
| `reason` | Why the tool didn't run: `no_matching_files`, `does_not_accept_files`, `command_not_found`, or `earlier_failure` |
| `files` | The paths its command was given, after mapping and filtering. Absent when it was given none. If a `prepare` command couldn't start, the paths the tool would have been given |
| `required` | `true` when the tool is [configured as required](configuration.md#tool-order-and-selection) |
| `install` | How to install a missing tool: its `install` command, or its `install` link |
| `failed_preparation` | The `prepare` command that ran and failed, with its `exit_status`, `stdout` and `stderr`. The tool was still tried, so its result may be out of date |

Minor releases may add fields, so ignore any you don't recognize.

Usage errors identify the problem in `error.code`:

| `error.code` | Problem |
| --- | --- |
| `unrecognized_selector` | An unknown tool, tag, or keyword |
| `missing_files` | An empty or missing `-f`/`--files` value |
| `missing_tags` | An empty or missing `-t`/`--tags` value |
| `missing_base` | `branched` can't compare against `origin/HEAD` |
| `git_error` | Git can't list the files for `staged`, `unstaged`, `modified`, or `untracked` |
| `history_error` | `failed` can't read or save `.reviewer_history.yml`, so a failure could be missing from it |
| `invalid_option` | An option Reviewer doesn't have |
| `missing_configuration` | No `.reviewer.yml` in the current directory |
| `invalid_configuration` | A `.reviewer.yml` that can't be read, a tool without a `review` command, or a setting of the wrong kind, such as text for `files`. `error.problems` lists each one with its `message`, and its `line`, `tool` and `setting` when known |

`--capabilities` returns the same report when its options or configuration can't be used. In text,
running without a `.reviewer.yml` offers to set one up and exits 0.

| Tool state | Execution fields | Compatibility flags |
|---|---|---|
| `passed`, `failed` | Command, status, and duration are populated; nil output fields are omitted | Omitted |
| `missing` | Command is present, status is `127`, any output from trying to run it is kept, and nil output fields are omitted | `missing: true` |
| `skipped`, `not_run` | Command, status, duration, stdout, and stderr are explicit JSON null | `skipped: true` only for `skipped` |

Consumers should use `state` whenever `schema_version >= 1`. For older payloads, check `skipped`,
then `missing`, then derive passed or failed from `success`. Compared with older payloads, a skipped
tool now has `success: false`, and its unavailable execution fields are null instead of zero or
omitted. Valid 1.x `Runner::Result.new` keyword calls and the legacy true-valued payload flags remain
supported through the 1.x line.

## File-scoped behavior

| Request | Tools with `files:` | Tools without `files:` |
|---|---|---|
| `rvw` | Run without a file filter | Run without a file filter |
| `rvw -f app/a.rb` | Run with `app/a.rb` | Skip |
| `rvw staged untracked` | Run with the deduplicated union | Skip |
| `rvw staged` with no staged files | Do not run | Do not run |
| `rvw failed` | Use the files that failed, or no file filter after a full run failed | Retry without a file filter |
| `rvw failed staged` | Use the newly resolved staged paths instead of the files that failed | Skip |
| `rvw failed -f app/a.rb` | Use `app/a.rb` instead of the files that failed | Skip |

Repeated `-f` options and Git selectors compose. For review and format execution, every `-f` or
`--files` occurrence requires at least one path; an empty or missing value exits 2 without running
any tool. Informational `--help` and `--version` requests, plus the `init` and `doctor` control
commands, exit before file-scope validation. A valid Git selector that finds no files is instead a
successful no-op because the selector itself was complete.

## The history file

Reviewer keeps `.reviewer_history.yml` beside `.reviewer.yml`. It holds what `failed` retries, the seed of
the last failure, recent timings, and when each `prepare` command last ran. It belongs to one checkout, so
add it to `.gitignore`. To start over, delete it.

When Reviewer can't read or save the file, a run still finishes with its own result and warns on standard
error. `rvw failed` and `fmt failed` check the file first and exit 2 before any tool runs, because a
failure could be missing from it. If saving fails after a retry has run, the retry keeps its own result.

## Exit statuses

| Status | Meaning |
|---|---|
| `0` | Every executed tool passed; skipped tools, and missing ones that aren't required, do not fail the run |
| `1` | At least one executed tool failed |
| `2` | Reviewer couldn't do what was asked, such as an unrecognized selector or an invalid configuration |
| `3` | No tool failed, but one marked `required` isn't installed |

A tool may pass with a nonzero process status when its `commands.max_exit_status` allows it. Reviewer
returns its own status above instead of forwarding the tool's process status.

A pipe replaces that status with the last command's, so `rvw | tail` exits 0 even when a tool failed.
Run `rvw` on its own, or use `set -o pipefail` in shells that support it.

### What a passing run doesn't tell you

Reviewer reports what each command's exit status says. A few passing runs prove less than they seem to:

- **`max_exit_status` can hide failures.** Any status up to it passes, unless the command couldn't
  start or was killed, so set it only for a tool whose low nonzero statuses mean something other than
  failure.
- **A test command can pass without running any tests.** RSpec fails when it finds none only with
  `config.fail_if_no_examples = true`.
- **A file-scoped run checks only those files.** Tools without a `files:` block are skipped, so run
  `rvw` without a scope before relying on them.
- **A failed `prepare` command doesn't fail the run.** The line `Couldn't prepare, so results may be out of date:`
  before the result names the tool. Add `--raw` to see what the command printed.
- **Skipped tools and optional missing tools don't fail the run.** Mark a tool `required: true` to fail
  when it isn't installed. To insist on particular checks, see
  [require specific checks](#require-specific-checks).

## Workflow examples

Before a commit, review staged files:

```console
rvw staged
```

For a pull request, review everything the branch changes, committed or not:

```console
rvw branched
```

This needs `origin/HEAD` and the history back to where the branch split from it. See
[target files](#target-files) for how to set up both.

After a failure, rerun only the failed tools:

```console
rvw failed
```

In CI, request JSON and use Reviewer's exit status as the gate:

```console
rvw --json
```

### For coding agents

- Run `rvw --capabilities` once to learn the tool names, tags, and keywords.
- Read the exit status directly rather than through `tail` or `grep`.
- With `--json`, check each tool's `state`. A run can succeed while a tool was skipped or missing.
- Pass paths with `-f`. A bare path is treated as a tool name. When the file exists, the error usually
  shows the command to use.
- Look for `Not a file:` before the result, or `not_files` in JSON. A run can pass without checking a path
  that was mistyped or had a line number. `No matching test:`, or `without_tests`, names changed files that no test
  was found for.
- Check `accepts_files` in `--capabilities` before limiting a tool to files. A tool without it is
  skipped.

### Require specific checks

`required: true` fails a run when a selected tool isn't installed, but not when it was skipped or left
out of the configuration. When some checks must have passed, save this script in the
project, list them by configuration key, and run it in CI instead of `rvw`:

```ruby
require 'json'
require 'open3'

required = %w[rubocop tests]

output, status = Open3.capture2('bundle', 'exec', 'rvw', '--json', binmode: true)
puts output
exit(status.exitstatus || 1) unless status.success?

report = JSON.parse(output)
abort 'Not a successful Reviewer report' unless report.values_at('schema_version', 'success') == [1, true]

passed = report['tools'].select { |tool| tool['state'] == 'passed' }.map { |tool| tool['tool'] }
unmet = required - passed
abort "Required checks did not pass: #{unmet.join(', ')}" if unmet.any?
```

See [recipes](recipes.md) for configuration examples. Return to the
[documentation index](README.md).
