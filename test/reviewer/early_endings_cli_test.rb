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
    YAML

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

    def test_no_matching_tools
      with_project(CONFIG) do |directory|
        assert_ends_early 'No matching tools found', directory, 'slow'
        assert_match(/Requested: slow\nAvailable: passing, manual/, rvw(directory, 'slow').stdout)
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
