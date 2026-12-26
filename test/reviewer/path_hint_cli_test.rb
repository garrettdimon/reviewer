# frozen_string_literal: true

require 'test_helper'
require_relative '../support/cli_project'

module Reviewer
  # A file path given as a tool name is still an error, but it shows the command that was meant
  class PathHintCLITest < Minitest::Test
    include CLIProject

    parallelize_me!

    CONFIG = <<~YAML
      tests:
        tags: [ruby, two words]
        commands:
          review: echo
          format: echo
        files:
          pattern: '*_test.rb'
      whole:
        commands:
          review: echo
    YAML

    FILES = { 'a_test.rb' => '', 'test/b_test.rb' => '', 'test/spaced name_test.rb' => '' }.freeze

    CORRECTIONS = {
      %w[a_test.rb] => 'rvw -f a_test.rb',
      %w[tests test/b_test.rb a_test.rb] => 'rvw tests -f a_test.rb,test/b_test.rb',
      %w[-t ruby test/b_test.rb] => 'rvw -t ruby -f test/b_test.rb',
      ['two words', 'a_test.rb'] => 'rvw two\ words -f a_test.rb',
      %w[test/b_test.rb -f a_test.rb] => 'rvw -f a_test.rb,test/b_test.rb',
      ['test/spaced name_test.rb'] => 'rvw -f test/spaced\ name_test.rb'
    }.freeze

    def test_a_path_shows_the_command_that_accepts_it
      with_project(CONFIG, files: FILES) do |directory|
        CORRECTIONS.each do |arguments, command|
          run = rvw(directory, *arguments)

          assert_equal 2, run.exit_status
          assert_includes run.stdout, "Pass files with -f: #{command}\n"
          assert_equal 0, rvw(directory, *command.shellsplit.drop(1)).exit_status, "#{command} must work"
        end
      end
    end

    def test_json_keeps_the_hint_apart_from_the_message
      with_project(CONFIG, files: FILES) do |directory|
        run = rvw(directory, 'a_test.rb', '--json')

        assert_equal ['Unrecognized: a_test.rb', 'Pass files with -f: rvw -f a_test.rb'],
                     run.json['error'].values_at('message', 'hint')
      end
    end

    def test_formatting_suggests_a_format_command
      with_project(CONFIG, files: FILES) do |directory|
        assert_match(/Pass files with -f: fmt -f a_test\.rb$/, fmt(directory, 'a_test.rb').stdout)
      end
    end

    def test_other_names_and_directories_get_no_file_hint
      with_project(CONFIG, files: { **FILES, 'a,b_test.rb' => '' }) do |directory|
        [%w[tset], %w[test], %w[a_test.rb tset], %w[-t a_test.rb], %w[a_test.rb:42], %w[a,b_test.rb]].each do |arguments|
          run = rvw(directory, *arguments)

          assert_equal 2, run.exit_status
          refute_match(/Pass files with -f/, run.stdout, arguments.inspect)
        end
      end
    end

    def test_a_branch_name_still_gets_the_branched_hint
      with_project(CONFIG) do |directory|
        assert_match(/'branched' always compares against/, rvw(directory, 'branched', 'origin/main').stdout)
      end
    end
  end
end
