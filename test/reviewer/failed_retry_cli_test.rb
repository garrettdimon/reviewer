# frozen_string_literal: true

require 'test_helper'
require_relative '../support/cli_project'

module Reviewer
  # `rvw failed` passes only once everything that failed has passed
  class FailedRetryCLITest < Minitest::Test
    include CLIProject

    parallelize_me!

    # Fails for a file that says `broken`, naming it only when it also says `named`. Files that say
    # `together` fail only in the same run. Without files, it checks every Ruby file.
    LINT = <<~SH
      #!/bin/sh
      echo "$@" >> log
      [ $# -gt 0 ] || set -- *.rb
      status=0
      for file; do
        grep -q broken "$file" && status=1
        grep -q named "$file" && echo "$file:1: broken"
      done
      [ "$(cat "$@" | grep -c together)" -gt 1 ] && status=1
      exit $status
    SH

    CONFIG = <<~YAML
      lint:
        name: Lint
        commands:
          prepare: echo prepare >> log; true
          review: bin/lint
        files:
          pattern: '*.rb'
    YAML

    FILES = { 'bin/lint' => LINT, 'a.rb' => '', 'b.rb' => '', 'c.rb' => '' }.freeze

    AGAIN = 'Those files pass. Checking everything that failed.'

    def test_files_that_were_not_named_are_checked_after_the_named_ones_pass
      with_lint('a.rb' => 'broken named', 'b.rb' => 'broken') do |directory|
        rvw(directory)

        assert_retry directory, exits: 1, checks: ['a.rb']
        write(directory, 'a.rb', '')

        assert_retry directory, exits: 1, checks: ['a.rb', '']
        write(directory, 'b.rb', '')
        assert_retry directory, exits: 0, checks: ['']
        assert_match(/No failures to retry/, rvw(directory, 'failed').last_line)
      end
    end

    def test_tools_with_the_same_settings_are_retried_separately
      tool = "  commands: { review: bin/lint }\n  files: { pattern: '*.rb' }\n"

      with_project("one:\n#{tool}two:\n#{tool}", files: { **FILES, 'b.rb' => 'broken' }) do |directory|
        rvw(directory, 'one', '-f', 'b.rb')
        rvw(directory, 'two', '-f', 'b.rb')

        assert_equal(%w[one two], rvw(directory, 'failed', '--json').json['tools'].map { |result| result['tool'] })
      end
    end

    def test_both_steps_show_as_one_tool
      with_lint('a.rb' => 'broken named', 'b.rb' => 'broken') do |directory|
        rvw(directory)
        write(directory, 'a.rb', '')
        text = rvw(directory, 'failed')
        tools = rvw(directory, 'failed', '--json').json['tools']

        assert_includes text.stdout, AGAIN
        assert_match(/\A✗ Lint failed \(/, text.last_line)
        assert_equal([['bin/lint', 'failed', nil]], tools.map { |tool| tool.values_at('command', 'state', 'files') })
      end
    end

    # Without `./`, a tool would read the name as an option
    def test_a_name_that_starts_with_a_dash_is_still_passed_as_a_path
      ['broken', 'broken named'].each do |contents|
        with_lint('-v.rb' => contents) do |directory|
          rvw(directory, '-f', './-v.rb')

          assert_retry directory, exits: 1, checks: ['./-v.rb'], message: contents
        end
      end
    end

    def test_a_failure_limited_to_files_is_retried_with_those_files
      with_lint('a.rb' => 'broken', 'b.rb' => 'broken') do |directory|
        rvw(directory, '-f', './a.rb')
        write(directory, 'a.rb', '')

        assert_retry directory, exits: 0, checks: ['a.rb']
      end
    end

    def test_files_that_fail_only_together_are_retried_together
      with_lint('a.rb' => "together\n", 'b.rb' => "together\n") do |directory|
        rvw(directory, '-f', 'a.rb,b.rb')
        %w[a.rb b.rb].each { |file| assert_equal 0, rvw(directory, '-f', file).exit_status }

        assert_retry directory, exits: 1, checks: ['a.rb b.rb']
      end
    end

    # Each leaves a file that failed out of reach, so only a full run can say whether it's fixed
    UNREACHABLE = {
      'deleted' => ->(directory) { File.delete(File.join(directory, 'a.rb')) },
      'filtered out' => ->(directory) { File.write(File.join(directory, '.reviewer.yml'), CONFIG.sub('*.rb', 'b*')) },
      'a tool that no longer takes files' =>
        ->(directory) { File.write(File.join(directory, '.reviewer.yml'), CONFIG[/.*(?=  files:)/m]) }
    }.freeze

    def test_a_file_that_cannot_be_checked_makes_the_retry_a_full_run
      UNREACHABLE.each do |change, make|
        with_lint('a.rb' => 'broken', 'b.rb' => 'broken', 'c.rb' => 'broken') do |directory|
          rvw(directory, '-f', 'a.rb,b.rb')
          make.call(directory)

          assert_equal [1, ['']], [retry_run(directory).exit_status, checks(directory)], change
        end
      end
    end

    # The named file is outside the tool's pattern, so it was skipped and the retry passed
    def test_a_named_file_the_tool_does_not_check_is_not_the_whole_retry
      with_lint('notes.txt' => '', 'a.rb' => 'broken') do |directory|
        write(directory, '.reviewer.yml', CONFIG.sub('review: bin/lint', 'review: echo notes.txt:1; bin/lint'))
        rvw(directory)

        assert_retry directory, exits: 1, checks: ['']
      end
    end

    # A backtrace can name files the review wasn't asked about, which may have problems of their own
    def test_a_retry_stays_within_the_files_that_were_asked_for
      with_lint('a.rb' => 'broken', 'b.rb' => 'broken') do |directory|
        write(directory, '.reviewer.yml', CONFIG.sub(/pattern.*/, "review: echo b.rb:1; bin/lint\n    pattern: '*.rb'"))
        rvw(directory, '-f', 'a.rb')

        assert_retry directory, exits: 1, checks: ['a.rb']
      end
    end

    def test_a_retry_prepares_once
      with_lint('a.rb' => 'broken named', 'b.rb' => 'broken') do |directory|
        rvw(directory)
        write(directory, 'a.rb', '')
        history = File.join(directory, '.reviewer_history.yml')
        File.write(history, File.read(history).gsub(/last_prepared_at: .*/, "last_prepared_at: '2020-01-01 00:00:00 UTC'"))
        retry_run(directory)

        assert_equal ['prepare', 'a.rb', ''], log(directory)
      end
    end

    def test_a_retry_in_two_steps_keeps_the_failed_preparation
      with_lint('a.rb' => 'broken named', 'b.rb' => '') do |directory|
        write(directory, '.reviewer.yml', CONFIG.sub(/prepare: .*/, 'prepare: exit 1'))
        rvw(directory)
        write(directory, 'a.rb', '')
        tool = rvw(directory, 'failed', '--json').json['tools'].first

        assert_equal ['bin/lint', 'exit 1'], [tool['command'], tool.dig('failed_preparation', 'command')]
      end
    end

    def test_minitest_failures_from_one_file
      test = "require 'minitest/autorun'\nclass OneTest < Minitest::Test\n  def test_one = assert(File.exist?('fixed'))\nend\n"
      config = "tests:\n  commands:\n    review: echo everything >> log; false\n  files:\n    review: ruby\n    pattern: '*_test.rb'\n"
      with_project(config, files: { 'one_test.rb' => test }) do |directory|
        assert_equal 1, rvw(directory, '-f', 'one_test.rb').exit_status
        assert_equal ['ruby one_test.rb', 1], failed_command(directory)
        write(directory, 'fixed', '')
        assert_equal ['ruby one_test.rb', 0], failed_command(directory)
      end
    end

    # Minitest Heat's report of a crash also names the code it went through, which isn't a test to run again
    def test_a_minitest_heat_crash_retries_only_the_test
      code = "def crash = File.exist?('fixed') || raise('broken')\n"
      test = "require 'minitest/autorun'\nrequire 'minitest/heat'\nrequire_relative '../lib/code'\n" \
             "class CodeTest < Minitest::Test\n  def test_code = assert(crash)\nend\n"
      config = "tests:\n  commands:\n    review: ruby test/code_test.rb\n  files:\n    review: ruby\n    pattern: '*_test.rb'\n"
      with_project(config, files: { 'lib/code.rb' => code, 'test/code_test.rb' => test }) do |directory|
        assert_match(%r{^\s+lib/code\.rb:1}, Rainbow::StringUtils.uncolor(rvw(directory).stdout))
        assert_equal ['ruby test/code_test.rb', 1], failed_command(directory)
        write(directory, 'fixed', '')
        assert_equal 0, rvw(directory, 'failed').exit_status
        assert_match(/No failures to retry/, rvw(directory, 'failed').last_line)
      end
    end

    def test_failures_recorded_by_an_older_version_are_all_checked
      history = "---\n:lint:\n  :last_status: :failed\n  :last_failed_files:\n  - a.rb\n  :last_seed: 1\n"
      with_lint('.reviewer_history.yml' => history, 'b.rb' => 'broken') do |directory|
        assert_retry directory, exits: 1, checks: ['a.rb', '']
      end
    end

    def test_a_file_that_disappears_during_the_retry_is_not_passed_over
      review = "review: sh -c 'bin/lint \"$@\"; status=$?; [ -e go ] && rm -f b.rb; exit $status' lint"
      with_project(CONFIG.sub('review: bin/lint', review),
                   files: FILES.merge('a.rb' => 'broken named', 'b.rb' => 'broken', 'c.rb' => 'broken')) do |directory|
        rvw(directory, '-f', 'a.rb,b.rb')
        write(directory, 'a.rb', '')
        write(directory, 'go', '')

        assert_retry directory, exits: 1, checks: ['a.rb', '']
      end
    end

    # The three ways `rvw failed` passes with a failure still recorded
    def test_exceptions_leave_the_failure_recorded
      {
        'only the files asked for' => [CONFIG, %w[-f b.rb], '✓ 1 tool passed'],
        'a renamed tool' => [CONFIG.sub('lint:', 'style:'), [], '- No tools ran. No previous run found'],
        'a missing optional tool' => [CONFIG.sub('bin/lint', 'absent-lint'), [], '- No tools ran: 1 missing']
      }.each do |exception, (config, arguments, last_line)|
        with_lint('a.rb' => 'broken') do |directory|
          rvw(directory)
          write(directory, '.reviewer.yml', config)
          run = rvw(directory, 'failed', *arguments)
          assert_equal [0, last_line], [run.exit_status, without_time(run.last_line)], exception

          write(directory, '.reviewer.yml', CONFIG)
          assert_equal 1, rvw(directory, 'failed').exit_status, exception
        end
      end
    end

    private

    # Checks the retry's exit status and the files given to each of its runs
    def assert_retry(directory, exits:, checks:, message: nil)
      assert_equal [exits, checks], [retry_run(directory).exit_status, checks(directory)], message
    end

    def with_lint(files, &) = with_project(CONFIG, files: FILES.merge(files), &)

    def write(directory, path, contents) = File.write(File.join(directory, path), contents)

    def log(directory) = File.readlines(File.join(directory, 'log'), chomp: true)

    # What the tool was given each time it ran
    def checks(directory) = log(directory) - ['prepare']

    def retry_run(directory)
      File.write(File.join(directory, 'log'), '')
      rvw(directory, 'failed')
    end

    def failed_command(directory)
      run = rvw(directory, 'failed', '--json')
      [run.json.dig('tools', 0, 'command'), run.exit_status]
    end
  end
end
