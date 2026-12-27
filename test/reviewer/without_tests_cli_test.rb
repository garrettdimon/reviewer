# frozen_string_literal: true

require 'test_helper'
require_relative '../support/cli_project'

module Reviewer
  # A changed file with no test is left out of the test command, so a run has to name it. Otherwise a
  # check mark for the other tests looks like a pass for that file too.
  class WithoutTestsCLITest < Minitest::Test
    include CLIProject

    parallelize_me!

    TESTS = <<~YAML
      tests:
        commands:
          review: 'printf "%s\\n"'
          format: 'printf "%s\\n"'
        files:
          pattern: '*_test.rb'
          map_to_tests: minitest
    YAML

    SPECS = "specs:\n  commands:\n    review: ls\n  files:\n    map_to_tests: rspec\n"
    LINT = "lint:\n  commands:\n    review: ls\n  files:\n    pattern: '*.rb'\n"

    FILES = %w[lib/a.rb lib/b.rb app/c.rb config/d.rb e.js test/a_test.rb].to_h { |path| [path, ''] }.freeze
    CHANGED = 'lib/a.rb,lib/b.rb,app/c.rb,config/d.rb,e.js'

    def test_a_run_names_each_source_file_that_has_no_test
      with_project(TESTS, files: FILES) do |directory|
        run = rvw(directory, '-f', CHANGED)

        assert_equal ['No matching test: app/c.rb, lib/b.rb', '✓ 1 tool passed'], ending(run, 2)
        assert_equal 0, run.exit_status
      end
    end

    def test_they_are_named_when_no_test_runs
      with_project(TESTS, files: FILES) do |directory|
        assert_equal ['Skipped, no matching files: Tests', 'No matching test: lib/b.rb', '- No tools ran: 1 skipped'],
                     ending(rvw(directory, '-f', 'lib/b.rb'), 3)
      end
    end

    def test_a_path_that_is_not_a_file_is_named_once_and_last
      with_project(TESTS, files: FILES) do |directory|
        assert_equal ['No matching test: lib/b.rb', 'Not a file: lib/typo.rb', '✓ 1 tool passed'],
                     ending(rvw(directory, '-f', 'lib/a.rb,lib/b.rb,lib/typo.rb'), 3)
      end
    end

    def test_json_lists_them_with_the_request
      with_project(TESTS, files: FILES) do |directory|
        assert_equal %w[app/c.rb lib/b.rb], rvw(directory, '-f', CHANGED, '--json').json.dig('request', 'without_tests')
        refute rvw(directory, '-f', 'lib/a.rb', '--json').json['request'].key?('without_tests')
      end
    end

    def test_a_file_that_another_tool_has_a_test_for_is_not_named
      with_project(TESTS + SPECS, files: FILES.merge('spec/b_spec.rb' => '')) do |directory|
        assert_equal %w[app/c.rb], rvw(directory, '-f', CHANGED, '--json').json.dig('request', 'without_tests')
      end
    end

    def test_a_file_named_like_a_test_runs_itself_and_is_not_named
      with_project(TESTS, files: FILES.merge('app/ab_test.rb' => '')) do |directory|
        report = rvw(directory, '-f', 'app/ab_test.rb', '--json').json

        assert_equal ['app/ab_test.rb'], report['tools'].first['files']
        refute report['request'].key?('without_tests')
        refute_includes rvw(directory, '-f', 'app/ab_test.rb').stdout, 'No matching test'
      end
    end

    def test_nothing_is_said_unless_a_selected_tool_looks_for_tests
      with_project(TESTS + LINT, files: FILES) do |directory|
        refute_includes rvw(directory, 'lint', '-f', CHANGED).stdout, 'No matching test'
        refute_includes fmt(directory, 'tests', '-f', CHANGED).stdout, 'No matching test'
        refute_includes rvw(directory).stdout, 'No matching test'
      end
    end

    private

    def ending(run, count) = without_time(run.stdout.chomp).lines(chomp: true).last(count)
  end
end
