# Upgrading

## From 1.2 to 1.3

Reviewer 1.2 could report a failed or incomplete check as a pass. 1.3 reports those as failures, so a run that
used to pass can now fail. As with any failure, the tools after it don't run.

Start with the settings to edit, then run your usual review and look up anything that fails below.

### Settings to edit

- **ESLint, Stylelint or Biome settings written by `rvw init`:** `fmt -f app.js` changes every file in the
  project, not only `app.js`. Add the tool's two lines under its `files:` in `.reviewer.yml`, with the package
  runner you use:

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

- **`skip_in_batch` or `disabled` set to `"false"`, `"no"` or `"off"` with quotes, or to `n` or `0`:** this turned the
  tool off. It now runs, and its `format` command can change files when you run `fmt`. To keep the tool off, use
  `skip_in_batch: true`.
- **An `env` or `flags` value that needs a shell:** the tool now gets each value exactly as written, so a shell no
  longer changes it. Move a flag to `review`, and an `env` value to each command that needs it. Do the same in
  `files.review` and `files.format` if you have them. This applies to:
  - A variable, such as `$HOME`. `$SEED` still works.
  - A file pattern or `~`, such as `*.rb` or `~/reports`.
  - Another command, such as `$(date)`, `a|tee` or `a;b`.

  Also remove quotes and backslashes that were there for the shell. For `name: '"abc"'`, write `name: abc`.
- **An `env` value of `''`:** it was ignored. It now empties the variable. Leave the value blank to keep ignoring it.
- **`flags` written as a list:** each item is now one flag. Write `seed 13` as `seed=13`, or use a mapping: `seed: 13`.
- **A `required` key on a tool:** Reviewer used to ignore it. It's now a setting, and must be `true` or `false`.
- **`pstore` limited to 0.2 in your Gemfile:** Reviewer now needs pstore 0.3. With that limit, Bundler stays on
  Reviewer 1.2.0 without an error. Raise the limit, then run `bundle update reviewer`.

### Tools that now fail

- **A gem is installed but isn't in your bundle:** its tool was skipped as "not installed" in a run of several
  tools. Add the gem to your bundle, enable its group, or set `skip_in_batch: true` to run the tool only when you
  name it. If the tool's `max_exit_status` is 1 or more, it passes, because RubyGems exits 1 for this error.
- **A tool fails without printing anything:** Reviewer ran it again and kept the second result. To see anything it
  only prints to a terminal, add `--raw`.
- **A `prepare` command isn't allowed to start:** Reviewer could run the review anyway. Make the script
  executable.
- **Files were skipped by mistake:** patterns such as `*.{js,ts}`, paths such as `./lib/user.rb` with
  `map_to_tests`, source files with tests in `test/lib` or `spec/lib`, and Git keywords in a subfolder now reach
  the files they should, so those checks can fail.
- **A tool asks a question or stops at a breakpoint:** it gets no answer and ends. Running one tool used to wait.
  - Run the tool with its own command when you need to type.
  - Remove `debugger` lines. Without input, Ruby's debugger can end a script early with exit status 0, which
    counts as a pass.
  - `npx` installs a missing package without asking, as it already did in a run of several tools. Use
    `npx --no-install` to prevent that.

### New warnings

- **`isn't a setting, so it's ignored`:** Reviewer never used that name in `.reviewer.yml`. Correct it, move it where the
  warning says, or remove it. Once a misspelled setting is corrected it takes effect, so a check can start to fail.

### Commands that now exit 2

- **`.reviewer.yml` is invalid, or is missing when you use `--json`:** a missing file used to exit 0. So could an
  invalid one, such as when a `review` command was blank or the mistake was in a tool that didn't run.
- **A setting in `.reviewer.yml` that Reviewer can't use:** these used to be ignored, skip the tool or break its command.
  - `skip_in_batch` or `disabled` with other text, such as `disabled: too slow`. Use `true` and put the reason in a
    comment.
  - A list or mapping as a value inside `env` or `flags`, such as `only: [a, b]`. Write it as text: `only: a,b`.
  - A list under `env`, such as `env: [STRICT=1]`. The tool never got those variables. Write `env: {strict: 1}`.
  - A name in `env` that a shell can't use, such as `my-option`. The tool didn't run with one.
- **`-t` without a tag:** it was ignored, so `rvw -t` ran every tool.
- **Git can't list your files:** `staged`, `unstaged`, `modified` and `untracked` stop before any tool runs. This
  includes running outside a repository, and `modified` before the first commit. Reviewer used to continue with
  whatever files were left, or review nothing and exit 0.
- **`rvw failed` or `fmt failed` when `.reviewer_history.yml` can't be read or written:** they check it before any
  tool runs, and the error says how to fix it.

### Retries

- **`rvw failed` checks everything that failed,** not only the files named in the output. It can exit 1 where it
  used to exit 0. After a full run fails, the retry that passes takes as long as a full run of that tool.
- **A `.reviewer_history.yml` from 1.2 doesn't say which files each review checked.** The first `rvw failed` can
  check the whole project, and the first `fmt failed` can format it. To avoid that, delete the file and run
  your usual review first.

### Scripts that read the output

- **Text:** the last lines changed. Scripts that search for `All passed`, `seconds`, `Skipped (no matching files)`,
  `stopped after failure` or `not_run` need updating, or can use `--json`.
- **JSON:** there are new fields. None were removed or renamed, and `schema_version` is still 1.

### `prepare` commands

- **A `prepare` command that fails is reported, and runs again next time.** Reviewer used to hide the failure and wait
  six hours. If yours can exit nonzero when nothing is wrong, make it exit 0.

Return to the [documentation index](README.md).
