# frozen_string_literal: true

require 'test_helper'
require_relative '../support/cli_project'

module Reviewer
  # A requested path that isn't a file reaches no tool, so a run has to name it. Otherwise a check
  # mark for the other files looks like a pass for all of them.
  class NotFilesCLITest < Minitest::Test
    include CLIProject

    parallelize_me!

    CONFIG = <<~YAML
      tests:
        commands:
          review: 'printf "%s\\n"'
          format: 'printf "%s\\n"'
        files:
          pattern: '*_test.rb'
          map_to_tests: minitest
    YAML

    ANY_PATH = "lint:\n  commands:\n    review: ls\n  files: {}\n"
    REMOVES = "tidy:\n  commands:\n    review: rm\n  files: {}\n"
    WHOLE_PROJECT = "audit:\n  commands:\n    review: echo\n"

    FILES = { 'test/a_test.rb' => '', 'test/b_test.rb' => '' }.freeze

    def test_a_run_names_each_path_that_is_not_a_file_just_before_its_result
      with_project(CONFIG, files: FILES) do |directory|
        run = rvw(directory, '-f', 'test/a_test.rb:10,test/b_test.rb,typo.rb', '-f', 'test')

        assert_equal ['Not a file: test/a_test.rb:10, typo.rb, test', '✓ 1 tool passed'], ending(run)
        assert_equal 0, run.exit_status
      end
    end

    def test_every_text_format_and_command_names_them
      with_project(CONFIG, files: FILES) do |directory|
        [%w[rvw --raw], %w[rvw --format summary], %w[fmt]].each do |program, *options|
          run = run_executable(program, directory, '-f', 'test/b_test.rb,typo.rb', *options)

          assert_equal ['Not a file: typo.rb', '✓ 1 tool passed'], ending(run), [program, *options].join(' ')
        end
      end
    end

    def test_a_run_that_skips_everything_names_them_too
      with_project(WHOLE_PROJECT) do |directory|
        assert_equal ['Not a file: typo.rb', '- No tools ran: 1 skipped'], ending(rvw(directory, '-f', 'typo.rb'))
      end
    end

    def test_json_lists_them_with_the_request
      with_project(CONFIG, files: FILES) do |directory|
        run = rvw(directory, '-f', 'test/a_test.rb:10,test/b_test.rb', '--json')

        assert_equal ['test/a_test.rb:10'], run.json.dig('request', 'not_files')
        assert run.json['success']
      end
    end

    def test_nothing_is_said_when_every_path_is_a_file
      with_project(CONFIG, files: FILES.merge('notes.md' => '')) do |directory|
        refute_includes rvw(directory, '-f', 'test/a_test.rb,notes.md').stdout, 'Not a file'
        refute rvw(directory, '-f', 'test/a_test.rb,notes.md', '--json').json['request'].key?('not_files')
      end
    end

    def test_a_folder_that_a_tool_was_given_is_not_named
      with_project(ANY_PATH, files: FILES) do |directory|
        run = rvw(directory, '-f', 'test', '--json')

        assert_equal ['test'], run.json.dig('tools', 0, 'files')
        refute run.json['request'].key?('not_files')
      end
    end

    def test_a_file_that_a_tool_removes_is_not_named
      with_project(REMOVES, files: { 'a.rb' => '' }) do |directory|
        refute_includes rvw(directory, '-f', 'a.rb').stdout, 'Not a file'
        refute_path_exists File.join(directory, 'a.rb')
      end
    end

    def test_a_deleted_file_from_git_is_not_named
      with_repository(CONFIG, files: FILES) do |directory|
        system(GIT_ENVIRONMENT, 'git', '-C', directory, 'add', '.', exception: true)
        File.delete(File.join(directory, 'test/a_test.rb'))

        refute_includes rvw(directory, 'staged').stdout, 'Not a file'
      end
    end

    private

    def ending(run) = without_time(run.stdout.chomp).lines(chomp: true).last(2)
  end
end
