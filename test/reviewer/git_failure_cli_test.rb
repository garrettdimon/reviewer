# frozen_string_literal: true

require 'test_helper'
require_relative '../support/cli_project'

module Reviewer
  # When Git can't list the files that were asked for, nothing runs
  class GitFailureCLITest < Minitest::Test
    include CLIProject

    # Every command leaves a file behind, so one that ran can't go unnoticed
    CONFIG = <<~YAML
      touch:
        commands:
          prepare: touch prepared
          review: touch reviewed
          format: touch formatted
        files:
          pattern: '*.rb'
    YAML

    KEYWORDS = %w[staged unstaged modified untracked].freeze

    def test_every_git_keyword_stops_outside_a_repository
      with_project(CONFIG) do |directory|
        KEYWORDS.each do |keyword|
          run = rvw(directory, keyword)

          assert_equal 2, run.exit_status, run.stdout
          assert_match(/Not a git repository/, run.stdout)
          assert_nothing_ran directory
        end
      end
    end

    def test_a_named_file_does_not_let_the_rest_be_ignored
      with_project(CONFIG, files: { 'a.rb' => '' }) do |directory|
        [rvw(directory, 'staged', '-f', 'a.rb'), fmt(directory, 'staged', '-f', 'a.rb'),
         rvw(directory, 'failed', 'staged', '-f', 'a.rb')].each do |run|
          assert_equal 2, run.exit_status, run.stdout
        end
        assert_nothing_ran directory
      end
    end

    def test_json_reports_the_git_failure
      with_project(CONFIG, files: { 'a.rb' => '' }) do |directory|
        run = rvw(directory, 'staged', '-f', 'a.rb', '--json')

        assert_equal 2, run.exit_status
        assert_equal %w[error git_error], [run.json['state'], run.json.dig('error', 'code')]
        assert_match(/Not a git repository/, run.json.dig('error', 'message'))
        assert_nothing_ran directory
      end
    end

    def test_modified_stops_before_the_first_commit
      with_repository(CONFIG, files: { 'a.rb' => '' }) do |directory|
        run = rvw(directory, 'modified')

        assert_equal 2, run.exit_status, run.stdout
        assert_match(/HEAD/, run.stdout)
        assert_nothing_ran directory
      end
    end

    # Git ignores a repository that belongs to another user, and says how to allow it
    def test_a_repository_git_does_not_trust_keeps_gits_advice
      with_repository(CONFIG) do |directory|
        [*KEYWORDS, 'branched'].each do |keyword|
          run = rvw(directory, keyword, env: { 'GIT_TEST_ASSUME_DIFFERENT_OWNER' => '1' })

          assert_equal 2, run.exit_status, keyword
          assert_match(/dubious ownership.*git config --global --add safe\.directory/m, run.stdout, keyword)
        end
      end
    end

    def test_git_that_cannot_be_started_is_a_git_failure
      denied = ->(*) { raise Errno::EACCES, 'git' }

      Open3.stub(:capture3, denied) do
        assert_equal "Git couldn't be started", Arguments::Files.new(provided: [], keywords: ['staged']).git_error.problem
        assert_match(/Permission denied/, Arguments::Files.new(provided: [], keywords: ['branched']).missing_base.fix)
      end
    end

    private

    def assert_nothing_ran(directory)
      assert_empty %w[prepared reviewed formatted] & Dir.children(directory)
    end
  end
end
