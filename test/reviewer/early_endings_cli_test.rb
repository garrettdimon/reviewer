# frozen_string_literal: true

require 'test_helper'
require_relative '../support/cli_project'

module Reviewer
  # A run that ends before any tool gives the same reason in text and JSON, and exits 0
  class EarlyEndingsCLITest < Minitest::Test
    include CLIProject

    parallelize_me!

    CONFIG = <<~YAML
      passing:
        commands:
          review: echo
      manual:
        skip_in_batch: true
        tags: [slow]
        commands:
          review: echo
        files:
          pattern: '*.rb'
    YAML

    # The requested file itself would be run in place of the command
    def test_a_blank_format_command_is_no_command
      config = "lint:\n  commands: { review: echo, format: ' ' }\n  files: {}\n"

      with_project(config, files: { 'bin/demo' => "#!/bin/sh\ntouch ran\n" }) do |directory|
        [%w[-f bin/demo], []].each do |arguments|
          assert_equal 'No tools support the requested format command', fmt(directory, *arguments, '--json').json['message']
        end
        refute_path_exists File.join(directory, 'ran')
      end
    end

    def test_nothing_to_retry_before_the_first_run
      with_project(CONFIG) { |directory| assert_ends_early 'No previous run found', directory, 'failed' }
    end

    def test_nothing_to_retry_after_a_passing_run
      with_project(CONFIG) do |directory|
        rvw(directory)

        assert_ends_early 'No failures to retry', directory, 'failed'
      end
    end

    def test_no_requested_files
      with_repository(CONFIG) do |directory|
        assert_ends_early 'No reviewable staged, unstaged files found', directory, 'staged', 'unstaged'
      end
    end

    # Without a tag, there's nothing more useful to say
    def test_no_matching_tools
      with_project("manual:\n  skip_in_batch: true\n  commands:\n    review: echo\n") do |directory|
        assert_ends_early 'No matching tools found', directory
        assert_match(/Available: manual/, rvw(directory).stdout)
      end
    end

    def test_a_tag_that_matches_only_tools_that_have_to_be_named
      with_project(CONFIG, files: { 'a.rb' => '' }) do |directory|
        {
          %w[-t slow] => 'rvw manual', %w[slow] => 'rvw manual', %w[failed -t slow] => 'rvw manual',
          %w[-t slow -f a.rb] => 'rvw manual -f a.rb' # Without the file, the command would check more
        }.each do |arguments, command|
          assert_ends_early "Matching tools run only when named: #{command}", directory, *arguments
        end
        assert_equal 2, rvw(directory, '-t', 'unknown').exit_status
      end
    end

    def test_a_tag_whose_tools_do_not_have_the_command
      with_project(CONFIG) do |directory|
        assert_includes fmt(directory, '-t', 'slow').stdout, 'No tools support the requested format command'
      end
    end

    def test_no_tools_with_the_command
      with_project(CONFIG) do |directory|
        text = fmt(directory, 'passing')

        assert_equal 'No tools support the requested format command', fmt(directory, 'passing', '--json').json['message']
        assert_match(/No tools support the requested format command/, text.stdout)
        refute_match(/✓/, text.stdout)
      end
    end

    private

    def assert_ends_early(message, directory, *)
      json = rvw(directory, *, '--json')

      assert_equal [0, 'empty', message], [json.exit_status, json.json['state'], json.json['message']]
      text = rvw(directory, *)

      assert_equal 0, text.exit_status
      assert_includes text.stdout, message
    end
  end
end
