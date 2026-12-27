# frozen_string_literal: true

require 'test_helper'
require_relative '../support/cli_project'

module Reviewer
  # `fmt failed` changes files, so it never reaches past what the latest failure was about
  class FailedFormatCLITest < Minitest::Test
    include CLIProject

    parallelize_me!

    CONFIG = <<~YAML
      lint:
        name: Lint
        commands:
          review: cat output 2>/dev/null; false
          format: echo
        files:
          review: cat output 2>/dev/null; false
          pattern: '*.rb'
    YAML

    WITHOUT_FILES = CONFIG[/.*(?=  files:)/m]
    FILES = { 'a.rb' => '', 'b.rb' => '', 'c.rb' => '' }.freeze

    EVERYTHING = 'echo'
    NONE = [nil, 'no_matching_files'].freeze

    # What each review was limited to, what it printed, and the format command that follows
    FAILURES = {
      'files, none named' => [[['a.rb', '']], 'echo a.rb'],
      'files, one named' => [[['a.rb,b.rb', 'b.rb:1: bad']], 'echo b.rb'],
      'files, another named' => [[['a.rb', 'c.rb:1: bad']], 'echo a.rb'],
      'everything, one named' => [[[nil, 'c.rb:1: bad']], 'echo c.rb'],
      'everything, none named' => [[[nil, '']], EVERYTHING],
      'everything, then files' => [[[nil, ''], ['a.rb', '']], 'echo a.rb'],
      'one file, then another' => [[['a.rb', ''], ['b.rb', '']], 'echo b.rb']
    }.freeze

    def test_only_what_the_latest_failure_was_about_is_formatted
      FAILURES.each do |failure, (reviews, command)|
        with_failures(reviews) { |directory| assert_equal [command, nil], formatted(directory), failure }
      end
    end

    def test_a_failure_in_a_folder_formats_only_the_file_named
      %w[lib . ./].each do |folder|
        with_failures([[folder, 'lib/a.rb:1: bad']], config: CONFIG.sub("pattern: '*.rb'", "flag: ''"),
                                                     files: { 'lib/a.rb' => '' }) do |directory|
          assert_equal ['echo lib/a.rb', nil], formatted(directory), folder
        end
      end
    end

    def test_files_that_are_gone_are_left_out
      with_failures([['a.rb,b.rb', '']]) do |directory|
        File.delete(File.join(directory, 'a.rb'))
        assert_equal ['echo b.rb', nil], formatted(directory)

        File.delete(File.join(directory, 'b.rb'))
        assert_equal NONE, formatted(directory)
        assert_equal ['Skipped, no matching files: Lint', '- No tools ran: 1 skipped'],
                     without_time(fmt(directory, 'failed').stdout).lines(chomp: true).last(2)
      end
    end

    def test_a_tool_that_can_no_longer_be_limited_is_skipped
      { CONFIG.sub('*.rb', '*.js') => NONE, WITHOUT_FILES => [nil, 'does_not_accept_files'] }.each do |config, expected|
        with_failures([['a.rb', '']]) do |directory|
          File.write(File.join(directory, '.reviewer.yml'), config)

          assert_equal expected, formatted(directory)
        end
      end
    end

    # Its reviews always check the whole project, so formatting that reaches no further than the failure
    def test_a_tool_that_never_takes_files_still_formats_the_project
      with_failures([[nil, 'a.rb:1: bad']], config: WITHOUT_FILES) do |directory|
        assert_equal [EVERYTHING, nil], formatted(directory)
      end
    end

    private

    def with_failures(reviews, config: CONFIG, files: FILES)
      with_project(config, files: files) do |directory|
        reviews.each do |files, output|
          File.write(File.join(directory, 'output'), output)
          rvw(directory, *(['-f', files] if files))
        end
        yield directory
      end
    end

    def formatted(directory)
      fmt(directory, 'failed', '--json').json['tools'].first.values_at('command', 'reason')
    end
  end
end
