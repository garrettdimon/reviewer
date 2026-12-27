# frozen_string_literal: true

require 'test_helper'
require 'support/cli_project'

module Reviewer
  class FailureReportingCLITest < Minitest::Test
    include CLIProject

    parallelize_me!

    FAILS_ONCE = "#!/bin/sh\necho run >> runs.log\n[ $(wc -l < runs.log) -gt 1 ]\n"
    KILLED = "#!/bin/sh\nkill -TERM $$\n"
    EVERY_MODE = [[], %w[--raw], %w[--json], %w[--format summary]].freeze

    def test_a_silent_failure_is_not_run_again
      EVERY_MODE.each do |mode|
        with_project(config('bin/flaky'), files: { 'bin/flaky' => FAILS_ONCE }) do |directory|
          result = rvw(directory, *mode)

          assert_equal 1, result.exit_status, "Expected `rvw #{mode.join(' ')}` to fail"
          assert_equal 1, File.readlines(File.join(directory, 'runs.log')).size
        end
      end
    end

    def test_a_setting_cannot_replace_the_exit_status_of_the_tool
      %w[flags env].product(['/save|load/', '/\d+|total/', 'a|cat', 'a;b', 'a&b']).each do |setting, value|
        tool = { 'commands' => { 'review' => 'bin/tool' }, setting => { 'name' => value } }

        with_project({ 'tool' => tool }.to_yaml, files: { 'bin/tool' => "#!/bin/sh\nexit 1\n" }) do |directory|
          run = rvw(directory, '--json')

          assert_equal [1, 'failed'], [run.exit_status, run.json.dig('tools', 0, 'state')], "#{setting}: #{value}"
        end
      end
    end

    def test_a_silent_failure_says_how_to_see_terminal_output
      with_project(config('"false"')) do |directory|
        assert_match(/no output.*--raw/im, rvw(directory).stdout)
      end
    end

    def test_apostrophes_in_two_settings_do_not_hide_the_command_between_them
      tool = { 'commands' => { 'review' => 'bin/tool' }, 'env' => { 'name' => "it's" }, 'flags' => { 'name' => "it's" } }

      with_project({ 'tool' => tool }.to_yaml, files: { 'bin/tool' => "#!/bin/sh\nexit 1\n" }) do |directory|
        assert_equal 1, rvw(directory).exit_status
      end
    end

    # RubyGems prints this for a gem outside the bundle, but so can a script that ran other checks,
    # or a check that quotes it
    def test_error_wording_does_not_decide_whether_a_tool_is_missing
      message = "can't find executable reek for gem reek"
      { '>&2; exit 1' => 1, '; exit 1' => 1, ">&2; echo '3 failed' >&2; exit 2" => 1, '>&2; exit 0' => 0 }.each do |ending, status|
        with_project(config('bin/tool'), files: { 'bin/tool' => "#!/bin/sh\necho \"#{message}\" #{ending}\n" }) do |directory|
          run = rvw(directory, '--json')

          assert_equal [status, %w[passed failed][status]], [run.exit_status, run.json.dig('tools', 0, 'state')], ending
        end
      end
    end

    def test_a_tool_killed_by_a_signal_fails
      EVERY_MODE.each do |mode|
        with_project(config('bin/killed'), files: { 'bin/killed' => KILLED }) do |directory|
          result = rvw(directory, *mode)

          assert_equal 1, result.exit_status
          assert_empty result.stderr
          assert_equal 143, result.json.dig('tools', 0, 'exit_status') if mode == %w[--json]
        end
      end
    end

    def test_a_missing_tool_keeps_its_output
      script = "#!/bin/sh\necho '3 tests failed'\nrvw-absent-tool\n"

      [[], %w[--format summary], %w[first]].each do |mode|
        with_project(config('bin/tool'), files: { 'bin/tool' => script }) do |directory|
          output = rvw(directory, *mode).stdout

          assert_equal 1, output.scan('3 tests failed').size, "Expected `rvw #{mode.join(' ')}` to show it once"
          assert_equal 1, output.scan(/rvw-absent-tool: .*not found/).size
        end
      end
    end

    def test_a_missing_tool_shows_its_error_after_long_output
      with_project(config('bin/tool'), files: { 'bin/tool' => "#!/bin/sh\nseq 1 20\nrvw-absent-tool\n" }) do |directory|
        assert_match(/\[10 more lines\]\n.*rvw-absent-tool: .*not found/, rvw(directory).stdout)
      end
    end

    def test_a_missing_tool_keeps_its_output_in_json
      script = "#!/bin/sh\necho '3 tests failed'\nrvw-absent-tool\n"

      with_project(config('bin/tool'), files: { 'bin/tool' => script }) do |directory|
        tool = rvw(directory, '--json').json['tools'].first

        assert_equal 'missing', tool['state']
        assert_equal "3 tests failed\n", tool['stdout']
        assert_match(/rvw-absent-tool: .*not found/, tool['stderr'])
      end
    end

    def test_summary_shows_errors_written_to_stderr
      script = "#!/bin/sh\necho 'on stdout'\necho 'on stderr' >&2\nexit 1\n"

      with_project(config('bin/tool'), files: { 'bin/tool' => script }) do |directory|
        output = rvw(directory, '--format', 'summary').stdout

        assert_match(/First:\non stdout\non stderr/, output)
      end
    end

    def test_a_command_that_cannot_be_started_is_a_failure
      { './tool' => /Permission denied/, './tool/x' => /Not a directory/ }.each do |command, reason|
        with_project(config(command), files: { 'tool' => "#!/bin/sh\n" }) do |directory|
          tool = rvw(directory, '--json').json['tools'].first

          assert_equal ['failed', 126], tool.values_at('state', 'exit_status')
          assert_match(reason, tool['stderr'])
          assert_equal 1, rvw(directory).stdout.scan(reason).size
        end
      end
    end

    def test_an_accepted_exit_status_never_covers_a_tool_that_did_not_finish
      ['bin/killed', './tool', 'true && ./tool'].each do |command|
        config = "first:\n  commands:\n    review: #{command}\n    max_exit_status: 255\n"
        with_project(config, files: { 'bin/killed' => KILLED, 'tool' => "#!/bin/sh\n" }) do |directory|
          assert_equal [1, 1], [rvw(directory).exit_status, rvw(directory, '--json').exit_status], command
        end
      end
    end

    def test_text_explains_a_command_without_permission_to_run
      with_project(config('./tool'), files: { 'tool' => "#!/bin/sh\n" }) do |directory|
        [%w[], %w[first], %w[--format summary]].each do |arguments|
          text = rvw(directory, *arguments)

          assert_equal [1, ''], [text.exit_status, text.stderr]
          assert_match(%r{Permission denied - \./tool.*✗ First failed}m, text.stdout)
        end
      end
    end

    def test_preparation_that_cannot_start_fails_the_tool_every_time
      [['./setup', '--json'], ['./setup'], ['./setup', '--raw'], ['true && ./setup', '--json']].each do |prepare, *mode|
        config = "first:\n  commands:\n    prepare: #{prepare}\n    review: touch reviewed\n"

        with_project(config, files: { 'setup' => "#!/bin/sh\n" }) do |directory|
          2.times do
            run = rvw(directory, *mode)

            assert_equal [1, ''], [run.exit_status, run.stderr], mode.inspect
            assert_match(/Permission denied/, run.stdout)
            refute_path_exists File.join(directory, 'reviewed')
          end
        end
      end
    end

    FAILED_PREPARATION = <<~YAML
      audit:
        commands:
          prepare: echo offline >&2; echo tried >> log; exit 4
          review: echo
      other:
        commands:
          review: echo
    YAML

    # A failed update can leave a tool checking old data, so its pass needs a warning
    def test_preparation_that_fails_is_reported_and_tried_again
      with_project(FAILED_PREPARATION) do |directory|
        [%w[], %w[audit], %w[--raw], %w[--format summary]].each.with_index(1) do |arguments, runs|
          run = rvw(directory, *arguments)

          assert_equal [0, ''], [run.exit_status, run.stderr], arguments.inspect
          assert_includes run.stdout, "Couldn't prepare, so results may be out of date: Audit\n✓ ", arguments.inspect
          assert_equal runs, File.readlines(File.join(directory, 'log')).size
        end
      end
    end

    # The preparation can be what installs the tool
    def test_preparation_that_fails_is_reported_for_a_missing_tool
      with_project("audit:\n  commands:\n    prepare: exit 1\n    review: absent-command\n") do |directory|
        assert_match(/1 not installed:.*Couldn't prepare.*: Audit\n- No tools ran: 1 missing/m, rvw(directory).stdout)
      end
    end

    def test_json_includes_what_a_failed_preparation_printed
      with_project(FAILED_PREPARATION) do |directory|
        audit, other = rvw(directory, '--json').json['tools']

        assert_equal({ 'exit_status' => 4, 'stdout' => '', 'stderr' => "offline\n" }, audit['failed_preparation'].except('command'))
        refute other.key?('failed_preparation')
      end
    end

    def test_a_successful_preparation_ends_the_warning
      config = "audit:\n  commands:\n    prepare: test -e online\n    review: echo\n"

      with_project(config) do |directory|
        assert_includes rvw(directory).stdout, "Couldn't prepare"
        write_project_file(directory, 'online', '')
        2.times { refute_includes rvw(directory).stdout, "Couldn't prepare" }
      end
    end

    def test_summary_keeps_the_reason_rake_aborted
      reason = "rake aborted!\nNameError: undefined local variable 'oops'"
      script = "#!/bin/sh\necho 'Loading'\necho \"#{reason}\" >&2\nexit 1\n"

      [%w[--format summary], []].each do |mode|
        with_project(config('bin/tool'), files: { 'bin/tool' => script }) do |directory|
          assert_includes rvw(directory, *mode).stdout, 'NameError: undefined local variable'
        end
      end
    end

    def test_preparation_that_cannot_start_is_the_command_reported
      config = "first:\n  commands:\n    prepare: ./setup\n    review: echo $SEED\n"

      with_project(config, files: { 'setup' => "#!/bin/sh\n" }) do |directory|
        assert_equal './setup', rvw(directory, '--json').json.dig('tools', 0, 'command')
        refute_match(/last_seed/, File.read(File.join(directory, '.reviewer_history.yml')))
      end
    end

    def test_a_tool_that_never_started_is_still_retried_with_the_same_files
      config = "first:\n  commands:\n    review: ./tool\n  files:\n    flag: ''\n"

      with_project(config, files: { 'tool' => "#!/bin/sh\necho a.rb:1:2\nexit 1\n", 'a.rb' => '' }) do |directory|
        [0o755, 0o644].each do |mode|
          File.chmod(mode, File.join(directory, 'tool'))
          rvw(directory)
        end

        assert_equal './tool a.rb', rvw(directory, 'failed', '--json').json.dig('tools', 0, 'command')
      end
    end

    private

    def config(command)
      <<~YAML
        first:
          commands:
            review: #{command}
        second:
          commands:
            review: echo second
      YAML
    end
  end
end
