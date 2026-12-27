# Configuration

Reviewer reads `.reviewer.yml` from the current directory. The file maps a tool key to its settings;
only `commands.review` is required.

```yaml
rubocop:
  commands:
    review: bundle exec rubocop --parallel
```

Run that tool with `rvw rubocop`. Run every tool included in the default batch with `rvw`.

## Tool order and selection

Tools run in YAML order. Put checks that should stop the review near the beginning: Reviewer stops
after the first executed failure, while a missing executable is reported and the batch continues, even
when the tool is `required`.

Set `skip_in_batch: true` to exclude a tool from bare `rvw` while keeping it available by an
explicit tool key. Tags select enabled tools that share a configured category. When only excluded tools have
the tag, nothing runs, the exit status is 0, and the result gives the command that names them.

```yaml
brakeman:
  name: Brakeman
  description: Scan a Rails application for security issues
  tags: [ruby, security]
  skip_in_batch: true
  commands:
    review: bundle exec brakeman --no-pager -q
```

A tool that isn't installed doesn't fail a run. Set `required: true` when it should:

```yaml
bundle_audit:
  required: true
  commands:
    install: gem install bundler-audit
    review: bundle-audit check --no-update
```

The other tools still run. If none of them fails, the run exits 3 and names the missing tool. The
setting applies only when the tool is selected and its command runs, so a tool skipped by a file scope
still doesn't fail the run. `rvw failed` retries only tools that ran, so select the tool by name once
it's installed.

Reviewer treats a tool as not installed when its command exits 127, as a shell does for a command it
can't find. A package manager may use another status: `bundle exec` exits 1 for a gem outside the
bundle. That's an ordinary failure, so it fails the run with or without `required`, unless
`max_exit_status` accepts the status.

`skip_in_batch` also accepts `yes`, `no`, `on` and `off`. Anything else is an error.

`disabled` is deprecated. Existing configurations still treat `disabled: true` as
`skip_in_batch: true`, but `skip_in_batch` wins when both keys are present. Replace `disabled` when
editing a configuration.

## Commands

```yaml
bundle_audit:
  commands:
    install: bundle exec gem install bundler-audit
    prepare: bundle exec bundle-audit update
    review: bundle exec bundle-audit check --no-update
    format: bundle exec bundle-audit update
    max_exit_status: 0
```

| Setting | Behavior |
|---|---|
| `commands.review` | Required command used by `rvw` |
| `commands.format` | Command used by `fmt`; tools without one are skipped during formatting |
| `commands.prepare` | Runs before review or format at most once every six hours, and is never given files. When it fails, the tool is still tried, the end of the run says its results may be out of date, and the next run tries it again. One that exists and can't be started fails the tool |
| `commands.install` | Recovery hint that Reviewer may display; Reviewer does not execute it |
| `commands.max_exit_status` | Highest review-command status considered successful; defaults to `0`. A command that's killed or can't be started always fails, unless it was one of several in a command such as `a && b` |

Commands in `.reviewer.yml` are shell strings owned by the project. Reviewer preserves each saved
command as configured, then applies only the explicit composition settings below. `commands.install`
is display-only: Reviewer has no installer and never executes it. Projects may replace or pin any
saved command without changing Reviewer's behavior.

## Command composition

Reviewer builds an executable command in this order:

1. Environment assignments from `env`.
2. The selected base command.
3. Configured `flags` for review commands.
4. Resolved file arguments when file targeting applies.

The base command is preserved as configured. With targeted files, `files.review` or `files.format`
replaces the corresponding base command when present; Reviewer then appends the same configured flags
and file arguments.

```yaml
tests:
  commands:
    review: bundle exec rake test
  files:
    review: bundle exec ruby -Itest -e 'ARGV.each { |file| require File.expand_path(file) }'
    pattern: "*_test.rb"
    map_to_tests: minitest
```

## File targeting

```yaml
rubocop:
  commands:
    review: bundle exec rubocop
    format: bundle exec rubocop --autocorrect
  files:
    review: bundle exec rubocop
    format: bundle exec rubocop --autocorrect
    flag: ""
    separator: " "
    pattern: "*.rb"
    map_to_tests: minitest
```

| Setting | Behavior |
|---|---|
| `files.review` | Replaces `commands.review` when files are targeted |
| `files.format` | Replaces `commands.format` when files are targeted |
| `files.flag` | Prefix before the resolved file list; empty means bare paths |
| `files.separator` | Joins multiple shell-escaped paths; defaults to one space |
| `files.pattern` | Keeps matching paths before the command runs |
| `files.map_to_tests` | Maps Ruby source paths to existing `minitest` or `rspec` test paths: `lib/user.rb` to `test/user_test.rb` and `test/lib/user_test.rb`. A review names the files that have none |

Only tools with a `files:` block receive resolved file arguments. File-scoped requests skip tools
without one so `rvw staged`, `rvw modified`, and `rvw -f ...` cannot expand into full-project checks.
Bare `rvw` still runs every tool in the default batch. See the
[file-scoped behavior matrix](usage.md#file-scoped-behavior) for explicit scopes, composed Git
selectors, and failed-run precedence.

Slashless patterns match each path's basename. Patterns containing `/` match normalized
repository-relative paths with pathname semantics. In path patterns, `**/` crosses directory
boundaries while bare `**` does not. Brace alternatives such as `'*.{js,ts}'` and
`'{lib,test}/**/*.rb'` work in both kinds. A path can also start with `./` or be a full path into the
project. Wildcards skip names that start with a dot, as in a shell: `*.yml` leaves out `.rubocop.yml`.
Source-to-test mapping runs before filtering, nonexistent resolved paths are omitted,
and resolver output retains each matched path's original form. Reviewer shell-escapes each resolved
path when appending it to the command.

Source-to-test mapping recognizes Ruby files under `app/` and `lib/`, preserves matching test files,
and omits mapped paths that do not exist. A file in those folders that's named like a test, such as
`app/models/ab_test.rb`, runs its own test when it has one, and otherwise runs itself. When it's
ordinary code and not a test, that run can pass without testing anything.

## Environment and flags

```yaml
tests:
  commands:
    review: bundle exec rake test
  env:
    testopts: --seed=$SEED
  flags:
    verbose:
```

Environment keys are uppercased and prepended as `KEY=value`. A key can have letters, numbers and `_`. A blank value
leaves the variable alone, and `''` empties it.

`$SEED` is replaced with a consistent random seed that `rvw failed` reuses.

Flags apply only to review commands. A one-character key becomes a short flag such as `-v`; longer
keys become long flags such as `--verbose`. Empty values produce a switch. Each value is text or a number, not a
list.

For a flag that needs `=`, write `flags` as a list, with one flag in each item: `flags: [verbose, name=user]`.

The tool gets each value in `env` and `flags` exactly as YAML reads it, apart from a line break at its end. Only `$SEED`
is replaced, unless it follows a backslash. So `name: /save|load \d+/` works, and `$HOME`, `*.rb` and `~` stay plain text.

`commands` are read by a shell. Put anything there that needs one, such as a variable, a file pattern or a pipe:

```yaml
tests:
  commands:
    review: REPORTS="$HOME/reports" bundle exec rake test
```

### Passwords and tokens

Keep them out of `.reviewer.yml`. The file is usually committed, and Reviewer prints each command with its `env` values,
including in CI logs and `--json`.

Set them where you run `rvw`, such as in your shell or your CI service's secrets. Every tool gets those variables with
nothing to add to `.reviewer.yml`, and Reviewer doesn't print them.

When a tool needs one under another name, refer to it in the command:

```yaml
audit:
  commands:
    review: SERVICE_KEY="$API_TOKEN" bin/audit
```

Reviewer prints `$API_TOKEN` as written, not its value. This doesn't work under `env`, where `$API_TOKEN` stays plain text.

## Tools that wait for input

Reviewer gives every tool empty input, so a prompt or a breakpoint such as `binding.irb` ends instead of
waiting. Run the tool with its own command when you need to type.

Remove `debugger` lines before a review. Without input, Ruby's debugger can end a script early with exit
status 0, and Reviewer can't tell that from a pass.

A pager or a password prompt can still wait, because it reads the terminal itself. Press Ctrl-C to stop it. Turn a
pager off in the tool's command, as with `brakeman --no-pager`, or use `rvw --json`.

## Links and failure guidance

```yaml
rubocop:
  links:
    home: https://rubocop.org
    install: https://docs.rubocop.org/rubocop/installation.html
    ignore_syntax: https://docs.rubocop.org/rubocop/configuration.html
    disable_syntax: https://docs.rubocop.org/rubocop/configuration.html
  commands:
    review: bundle exec rubocop
```

`links.ignore_syntax` and `links.disable_syntax` may be shown after a review failure. Link values are
informational and are never executed.

## Summary details

Summary output can extract a detail from captured standard output:

```yaml
tests:
  commands:
    review: bundle exec rake test
  summary:
    pattern: "(\\d+) tests?"
    label: "\\1 tests"
```

`summary.pattern` is matched case-insensitively. `summary.label` is required when a pattern is
configured; numbered captures such as `\\1` are replaced with values from the match.

When extraction succeeds, `--format summary` prints the configured label after the tool's timing and
`--json` includes it as `detail_summary` in that tool's result. The JSON key is absent when the
configuration is incomplete or standard output does not match. This project-defined label is display
text for consumers to surface, not a structured value to parse.

## Complete example

The repository's [example configuration](../.reviewer.example.yml) is the copyable reference for all
supported settings. For task-oriented examples, see [recipes](recipes.md). Return to the
[documentation index](README.md).
