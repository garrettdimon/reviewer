# frozen_string_literal: true

require 'test_helper'
require_relative '../support/cli_project'

module Reviewer
  # Whatever goes wrong before a run, a caller that asked for JSON gets the documented error report
  class JSONErrorsCLITest < Minitest::Test
    include CLIProject

    parallelize_me!

    WORKING = <<~YAML
      echo:
        commands:
          review: echo reviewed
        files:
          pattern: '*.rb'
    YAML

    # `CombinationsCLITest` covers settings with the wrong kind of value
    INVALID_CONFIGURATIONS = {
      'a syntax error' => 'tools: [',
      'an empty file' => '',
      'no review command' => "tests:\n  commands:\n    format: echo\n",
      'an exit status that is not a number' => "tests:\n  commands:\n    review: echo\n    max_exit_status: '1'\n",
      'a variable name that a shell would run' => "tests:\n  env: { 'a;b': x }\n  commands:\n    review: echo\n",
      'a variable name that starts a comment' => "tests:\n  env: { '#a': x }\n  commands:\n    review: echo\n",
      'a null character in a value' => "tests:\n  env: { opts: \"a\\0b\" }\n  commands:\n    review: echo\n",
      'a null character in a command' => "tests:\n  commands:\n    review: \"echo a\\0b\"\n",
      'a tool named with a number' => "1:\n  commands:\n    review: echo\n",
      'a tool named with a word YAML reads as true' => "yes:\n  commands:\n    review: echo\n",
      'a file saved as UTF-16' => "\uFEFFtests:\n  commands:\n    review: echo\n".encode('UTF-16LE'),
      'skip_in_batch that is neither on nor off' => "tests:\n  skip_in_batch: maybe\n  commands:\n    review: echo\n",
      'a reason in place of true for disabled' => "tests:\n  disabled: too slow\n  commands:\n    review: echo\n",
      'an unsupported value' => "tests:\n  since: 2026-01-01\n  commands:\n    review: echo\n",
      'an alias' => "a: &a\n  commands:\n    review: echo\nb: *a\n"
    }.freeze

    EMPTY_ERROR_REPORT = {
      'schema_version' => 1,
      'state' => 'error',
      'summary' => Report.empty_summary.transform_keys(&:to_s),
      'tools' => []
    }.freeze

    def test_json_reports_a_missing_configuration
      with_project(nil) do |directory|
        [%w[--json], %w[--format json], %w[tests --json], %w[--capabilities]].each do |arguments|
          assert_error_report 'missing_configuration', rvw(directory, *arguments)
        end
        assert_error_report 'missing_configuration', fmt(directory, '--json')
      end
    end

    def test_json_reports_an_invalid_configuration
      INVALID_CONFIGURATIONS.each do |problem, config|
        with_project(config) do |directory|
          assert_error_report 'invalid_configuration', rvw(directory, '--json'), problem
        end
      end
    end

    def test_a_name_that_yaml_reads_as_something_else_works_in_quotes
      with_project("\"1\":\n  commands:\n    review: echo\n") do |directory|
        assert_equal '1', rvw(directory, '1', '--json').json.dig('tools', 0, 'tool')
        assert_equal 2, rvw(directory, '2').exit_status
      end
    end

    def test_disabled_is_not_checked_when_skip_in_batch_replaces_it
      with_project("tests:\n  skip_in_batch: false\n  disabled: too slow\n  commands:\n    review: echo\n") do |directory|
        assert_equal 'passed', rvw(directory, '--json').json.dig('tools', 0, 'state')
      end
    end

    def test_a_blank_setting_is_valid
      blank = %w[tags links env flags files summary].map { |setting| "  #{setting}:\n" }.join

      with_project("tests:\n#{blank}  commands:\n    review: echo\n") do |directory|
        assert_equal 'passed', rvw(directory, '--json').json.dig('tools', 0, 'state')
        assert_equal 'tests', rvw(directory, 'doctor', '--json').json.dig('configured_tools', 0, 'key')
      end
    end

    FALSE_SETTINGS = <<~YAML
      tests:
        env: false
        flags: false
        commands: { review: echo, format: false, prepare: false, install: false }
        files: { review: false, format: false, flag: false, separator: false, pattern: false, map_to_tests: false }
        summary: { pattern: false, label: false }
    YAML

    # As in 1.2, where false turned an optional setting off
    def test_false_leaves_a_setting_out
      with_project(FALSE_SETTINGS, files: { 'a.rb' => '' }) do |directory|
        assert_equal 'echo a.rb', rvw(directory, '-f', 'a.rb', '--json').json.dig('tools', 0, 'command')
        assert_equal 'No tools support the requested format command', fmt(directory, '--json').json['message']
      end
    end

    def test_capabilities_give_the_text_of_each_command
      with_project(FALSE_SETTINGS) do |directory|
        commands = rvw(directory, '--capabilities').json.dig('tools', 0, 'commands')

        assert_equal({ 'review' => 'echo', 'format' => false }, commands)
      end
    end

    def test_a_summary_label_can_be_a_number
      with_project("tests:\n  commands: { review: echo ok }\n  summary: { pattern: ok, label: 1 }\n") do |directory|
        assert_equal '1', rvw(directory, '--json').json.dig('tools', 0, 'detail_summary')
      end
    end

    def test_links_that_are_blank_or_text_do_not_crash_a_failure
      ['links:', 'links: https://example.com'].each do |setting|
        with_project("tests:\n  #{setting}\n  commands:\n    review: exit 1\n") do |directory|
          run = rvw(directory)

          assert_equal 1, run.exit_status
          assert_empty run.stderr
        end
      end
    end

    # The flags ran in 1.2, so they still do. The tags used to crash.
    def test_other_ways_to_write_a_setting_still_work
      { 'flags: [color, q]' => 'echo --color -q', 'tags: x' => 'echo', 'tags: [x, 1, ~]' => 'echo' }
        .each do |setting, command|
        with_project("tests:\n  tags: [x]\n  #{setting}\n  commands:\n    review: echo\n") do |directory|
          assert_equal command, rvw(directory, '-t', 'x', '--json').json.dig('tools', 0, 'command'), setting
        end
      end
    end

    def test_a_threshold_can_be_any_number
      with_project("tests:\n  commands:\n    review: exit 1\n    max_exit_status: 1.0\n") do |directory|
        assert_equal 'passed', rvw(directory, '--json').json.dig('tools', 0, 'state')
      end
    end

    def test_json_reports_a_configuration_it_cannot_read
      with_project(nil) do |directory|
        Dir.mkdir(File.join(directory, '.reviewer.yml'))

        assert_error_report 'invalid_configuration', rvw(directory, '--json')
        assert_error_report 'invalid_configuration', rvw(directory, '--capabilities')
      end
    end

    def test_text_explains_an_invalid_configuration_without_a_backtrace
      with_project('tools: [') do |directory|
        run = rvw(directory)

        assert_equal 2, run.exit_status
        assert_match(/isn't valid YAML/, run.stdout)
        assert_empty run.stderr
      end
    end

    def test_json_reports_an_invalid_option
      with_project(WORKING) do |directory|
        [%w[--json --bogus], %w[--bogus --json], %w[--bogus -rj], %w[--bogus --format=json],
         %w[--bogus --format json], %w[--bogus -c]].each do |arguments|
          assert_error_report 'invalid_option', rvw(directory, *arguments), arguments.join(' ')
        end
        assert_match(/Run `rvw --help`.*unknown option/m, rvw(directory, '--bogus').stdout)
        assert_match(/Run `rvw --help`.*unknown option/m, rvw(directory, '--bogus', '--', '--json').stdout)
      end
    end

    def test_a_missing_file_list_does_not_hide_the_request_for_json
      with_project(WORKING) do |directory|
        assert_error_report 'missing_files', rvw(directory, '--capabilities', '-f')
        assert_error_report 'invalid_option', rvw(directory, '--bogus', '-f', '--json')
        assert_error_report 'invalid_option', rvw(directory, '--bogus', '-f', '--format', 'json')
      end
    end

    def test_an_option_without_a_value_does_not_take_the_next_one
      with_project(WORKING) do |directory|
        [%w[-t --json], %w[--json --tags], %w[-jt], ['--json', '-t', ' , '],
         %w[--json -t -t echo], %w[--capabilities -t]].each do |arguments|
          assert_error_report 'missing_tags', fmt(directory, *arguments), arguments.join(' ')
        end
        assert_equal 'passed', rvw(directory, '--format', '--json').json.dig('tools', 0, 'state')
      end
    end

    TWO_PROBLEMS = "lint:\n  env: x\n  commands: {review: x}\nspec: x\n"

    def test_text_shows_every_configuration_problem_and_ends_with_the_result
      with_project(TWO_PROBLEMS) do |directory|
        lines = rvw(directory).stdout.lines.map(&:chomp).reject(&:empty?)

        assert_equal(['Line 2: `env`', "Line 4: 'spec", '✗ No tools ran'], lines.map { |line| line[/\A(Line \d: .{5}|✗ No tools ran)/] })
        assert_match(/has 2 problems to fix\z/, lines.last)
        assert_match(/Line 2: `env`.*Line 4: 'spec'/m, rvw(directory, 'doctor').stdout)
      end
    end

    def test_json_lists_every_configuration_problem
      with_project(TWO_PROBLEMS) do |directory|
        error = rvw(directory, '--json').json['error']
        places = error['problems'].map { |problem| problem.values_at('line', 'tool', 'setting') }

        assert_equal [[2, 'lint', 'env'], [4, 'spec', nil]], places
        error['problems'].each { |problem| assert_includes error['message'], problem['message'] }
      end
    end

    def test_json_wins_over_raw
      with_project(WORKING) do |directory|
        run = rvw(directory, '--json', '--raw')

        assert_equal 0, run.exit_status
        assert_equal "reviewed\n", run.json.dig('tools', 0, 'stdout')
      end
    end

    def test_file_names_work_in_any_locale
      with_project(WORKING, files: { 'café.rb' => '' }) do |directory|
        [{}, { 'LC_ALL' => 'C' }, { 'LC_ALL' => 'en_US.UTF-8' }].each do |env|
          tool = rvw(directory, '--json', '-f', 'café.rb', env: env).json['tools'].first

          assert_equal ["echo reviewed #{'café.rb'.shellescape}", "reviewed café.rb\n"], tool.values_at('command', 'stdout')
          assert_match(/reviewed café\.rb/, rvw(directory, '-f', 'café.rb', env: env).stdout)
        end
      end
    end

    def test_json_reports_a_non_ascii_name_it_does_not_recognize
      with_project(WORKING) do |directory|
        assert_error_report 'unrecognized_selector', rvw(directory, '--json', 'café', env: { 'LC_ALL' => 'C' })
      end
    end

    private

    def assert_error_report(code, run, context = nil)
      assert_equal [2, ''], [run.exit_status, run.stderr], context
      error = run.json['error']

      assert_equal code, error['code'], context
      refute_empty error['message'], context
      assert_equal EMPTY_ERROR_REPORT, run.json.except('error'), context
    end
  end
end
