# frozen_string_literal: true

require 'test_helper'
require_relative '../support/cli_project'

module Reviewer
  # A history file that can't be read or saved never crashes a run or changes its result. Only
  # `failed` stops, because a failure it can't see would look like a pass.
  class UnusableHistoryCLITest < Minitest::Test
    include CLIProject

    parallelize_me!

    HISTORY = '.reviewer_history.yml'

    CONFIG = <<~YAML
      tests:
        name: Tests
        commands:
          prepare: 'true'
          review: 'true'
          format: 'true'
    YAML

    FAILING = <<~YAML
      tests:
        commands:
          review: 'false'
      other:
        commands:
          review: 'true'
    YAML

    DENIED = "Can't use .reviewer_history.yml: Permission denied"
    DAMAGED = "Can't use .reviewer_history.yml: it's damaged"

    WARNINGS = {
      DENIED => "#{DENIED}. `rvw failed` may miss failures until you make it and its folder readable and writable, " \
                "then run the same review again.\n",
      DAMAGED => "#{DAMAGED}. `rvw failed` may miss failures until you delete it, then run the same review again.\n"
    }.freeze

    DAMAGED_FILES = {
      'not YAML' => "---\n:tests: [unclosed",
      'not a mapping' => "---\n- one\n",
      'a tool that is not a mapping' => "---\n:tests: passed\n",
      'an object' => "---\n:tests: !ruby/object:OpenStruct {}\n"
    }.freeze

    SAVED = "---\n:tests:\n  :last_status: :failed\n"

    def test_a_damaged_file_is_left_alone_and_the_run_finishes
      DAMAGED_FILES.each do |problem, contents|
        with_project(CONFIG, files: { HISTORY => contents }) do |directory|
          assert_warned_and_passed(directory, DAMAGED, problem)
          assert_equal contents, File.read(File.join(directory, HISTORY)), problem
        end
      end
    end

    # The seed becomes part of a shell command
    def test_a_damaged_seed_is_ignored
      with_project(CONFIG.sub("review: 'true'", "review: 'true $SEED'"),
                   files: { HISTORY => "---\n:tests:\n  :last_seed: 1; touch ran\n" }) do |directory|
        runs = [rvw(directory, 'failed'), rvw(directory), rvw(directory)]

        assert_equal [2, 0, 0], runs.map(&:exit_status)
        assert_equal ['', WARNINGS[DAMAGED], ''], runs.map(&:stderr)
        refute_path_exists File.join(directory, 'ran')
      end
    end

    def test_a_file_or_folder_without_permission
      {
        'read-only file' => [HISTORY, 0o444],
        'unreadable file' => [HISTORY, 0o000],
        'read-only folder' => ['.', 0o555]
      }.each do |problem, (path, mode)|
        with_project(CONFIG, files: { HISTORY => SAVED }) do |directory|
          with_mode(File.join(directory, path), mode) do
            assert_warned_and_passed(directory, DENIED, problem)
            assert_failed_stops(directory, DENIED, problem)
          end
        end
      end
    end

    def test_failed_stops_on_a_damaged_file_before_running_anything
      with_project(CONFIG.gsub("'true'", 'touch ran'), files: { HISTORY => DAMAGED_FILES['not YAML'] }) do |directory|
        assert_failed_stops(directory, DAMAGED, 'damaged')
        refute_path_exists File.join(directory, 'ran')
      end
    end

    def test_a_failure_keeps_its_exit_status_and_last_line
      with_project(FAILING, files: { HISTORY => SAVED }) do |directory|
        with_mode(File.join(directory, HISTORY), 0o444) do
          run = rvw(directory)

          assert_equal [1, WARNINGS[DENIED]], [run.exit_status, run.stderr]
          assert_match(/\A✗ Tests failed.* 1 not run/, run.last_line)
        end
      end
    end

    def test_a_retry_keeps_its_own_result_when_saving_it_fails
      { 'true' => 0, 'false' => 1 }.each do |ending, exit_status|
        config = "tests:\n  commands:\n    review: chmod 444 #{HISTORY}; #{ending}\n"
        with_project(config, files: { HISTORY => SAVED }) do |directory|
          run = rvw(directory, 'failed')

          assert_equal [exit_status, WARNINGS[DENIED]], [run.exit_status, run.stderr], ending
          assert_match(/:last_status: :failed/, File.read(File.join(directory, HISTORY)), ending)
        end
      end
    end

    # A pass, or formatting, between a failure and its retry doesn't change what the retry checks
    def test_a_retry_uses_the_seed_that_failed
      config = "tests:\n  commands:\n    review: 'test -f pass || ! echo $SEED'\n    format: echo $SEED\n"
      with_project(config) do |directory|
        seed = rvw(directory, '--json').json.dig('tools', 0, 'stdout')
        fmt(directory)

        assert_equal seed, rvw(directory, 'failed', '--json').json.dig('tools', 0, 'stdout')
      end
    end

    private

    def assert_warned_and_passed(directory, warning, message)
      text = rvw(directory)
      json = rvw(directory, '--json')

      assert_equal [0, WARNINGS[warning]], [text.exit_status, text.stderr], message
      assert_match(/\A✓ 1 tool passed/, text.last_line, message)
      assert_equal [0, WARNINGS[warning], true], [json.exit_status, json.stderr, json.json['success']], message
    end

    def assert_failed_stops(directory, problem, message)
      [rvw(directory, 'failed'), fmt(directory, 'failed')].each do |run|
        assert_equal [2, "✗ No tools ran. #{problem}", ''], [run.exit_status, run.last_line, run.stderr], message
      end

      report = rvw(directory, 'failed', '--json')
      assert_equal [2, 'history_error'], [report.exit_status, report.json.dig('error', 'code')], message
    end

    def with_mode(path, mode)
      skip 'Permissions never stop the root user' if Process.uid.zero?

      original = File.stat(path).mode
      File.chmod(mode, path)
      yield
    ensure
      File.chmod(original, path) if original
    end
  end
end
