# frozen_string_literal: true

require 'test_helper'
require_relative '../support/cli_project'

module Reviewer
  # A required tool that isn't installed fails the run without stopping the other tools
  class RequiredToolsCLITest < Minitest::Test
    include CLIProject

    parallelize_me!

    CONFIG = <<~YAML
      herb:
        name: Herb
        required: true
        commands:
          install: gem install herb
          review: absent-herb
          format: absent-herb --fix
        files:
          pattern: '*.erb'
      passing:
        name: Passing
        commands:
          review: echo
          format: echo
        files:
          pattern: '*.rb'
      optional:
        name: Optional
        required: false
        commands:
          review: absent-optional
      broken:
        skip_in_batch: true
        name: Broken
        commands:
          review: 'false'
    YAML

    FILES = { 'a.rb' => '', 'a.erb' => '' }.freeze

    def test_the_other_tools_still_run
      with_project(CONFIG) do |directory|
        run = rvw(directory)

        assert_equal 3, run.exit_status
        assert_equal ['  Herb                  gem install herb', '  Optional'],
                     run.stdout.lines(chomp: true).grep(/^  (Herb|Optional)/)
        assert_equal ['To retry: rvw herb', '✗ Herb is required but not installed, 1 tool passed, 1 missing'],
                     without_time(run.stdout).lines(chomp: true).last(2)
      end
    end

    def test_each_way_to_run_a_required_tool
      {
        %w[herb] => [3, '✗ Herb is required but not installed'],
        %w[herb --raw] => [3, '✗ Herb is required but not installed'],
        %w[--format summary] => [3, '✗ Herb is required but not installed, 1 tool passed, 1 missing'],
        %w[-f a.erb] => [3, '✗ Herb is required but not installed, 2 skipped'],
        %w[-f a.rb] => [0, '✓ 1 tool passed, 2 skipped'],
        %w[optional] => [0, '- No tools ran: 1 missing'],
        %w[herb passing broken] => [1, '✗ Broken failed, 1 required tool missing, 1 tool passed'],
        %w[herb optional broken] => [1, '✗ Broken failed, 1 required tool missing, 1 missing']
      }.each do |arguments, expected|
        with_project(CONFIG, files: FILES) do |directory|
          run = rvw(directory, *arguments)

          assert_equal expected, [run.exit_status, without_time(run.last_line)], arguments.inspect
        end
      end
    end

    def test_a_failure_is_not_answered_with_another_tools_command
      with_project(CONFIG, files: FILES) do |directory|
        refute_match(/To retry/, rvw(directory, 'herb', 'broken').stdout)
      end
    end

    def test_the_retry_command_escapes_a_key_with_a_space
      with_project("my check:\n  required: true\n  commands:\n    review: missing-tool\n") do |directory|
        assert_match(/^To retry: rvw my\\ check$/, rvw(directory).stdout)
      end
    end

    def test_a_run_limited_to_files_is_never_retried_without_them
      with_project(CONFIG, files: FILES) do |directory|
        assert_match(/^To retry: fmt herb$/, fmt(directory).stdout)

        [fmt(directory, '-f', 'a.erb'), rvw(directory, '-f', 'a.erb')].each do |run|
          assert_equal 3, run.exit_status
          refute_match(/To retry/, run.stdout)
        end
      end
    end

    def test_json_says_which_tool_was_required
      with_project(CONFIG) do |directory|
        run = rvw(directory, '--json')

        assert_equal [3, false], [run.exit_status, run.json['success']]
        states = run.json['tools'].map { |tool| tool.values_at('state', 'required') }
        assert_equal [['missing', true], ['passed', nil], ['missing', nil]], states
      end
    end

    def test_retrying_failures_leaves_it_out
      with_project(CONFIG) do |directory|
        assert_equal 3, rvw(directory).exit_status
        assert_equal '- No tools ran. No failures to retry', rvw(directory, 'failed').last_line
      end
    end

    def test_the_setting_must_be_true_or_false
      with_project("herb:\n  required: 'yes'\n  commands:\n    review: echo\n") do |directory|
        run = rvw(directory, '--json')

        assert_equal [2, 'invalid_configuration'], [run.exit_status, run.json.dig('error', 'code')]
        assert_match(/`required` for 'herb' is text, but has to be true or false/, run.json.dig('error', 'message'))
      end
    end
  end
end
