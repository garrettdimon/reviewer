# frozen_string_literal: true

require 'test_helper'

module Reviewer
  class Tool
    class FailureRecordTest < Minitest::Test
      EVERYTHING = FailureRecord::EVERYTHING

      def setup
        @directory = Dir.mktmpdir
        @history = History.new(file: File.join(@directory, 'history.yml'))
        @record = FailureRecord.new(@history, :lint)
      end

      def teardown = FileUtils.remove_entry(@directory)

      # Each run is the files it was given, or nil for everything, and whether it passed
      RUNS = {
        'a full run' => [[[nil, :failed]], EVERYTHING],
        'two runs of different files' => [[[%w[a], :failed], [%w[b], :failed]], %w[b a]],
        'overlapping runs' => [[[%w[a b], :failed], [%w[b c], :failed]], %w[b c a]],
        'files, then everything' => [[[%w[a], :failed], [nil, :failed]], EVERYTHING],
        'everything, then files' => [[[nil, :failed], [%w[a], :failed]], EVERYTHING],
        'one file, then it with an earlier one' => [[[%w[b], :failed], [%w[a b], :failed]], %w[a b]],
        'a pass of something else' => [[[%w[a], :failed], [%w[b], :passed]], %w[a]],
        'a pass of only part' => [[[%w[a b], :failed], [%w[a], :passed]], %w[a b]],
        'separate passes of files that failed together' =>
          [[[%w[a b], :failed], [%w[a], :passed], [%w[b], :passed]], %w[a b]],
        'a file passing after everything failed' => [[[nil, :failed], [%w[a], :passed]], EVERYTHING],
        'a pass of the same file, typed differently' => [[[%w[./a], :failed], [%w[a], :passed]], nil],
        'a pass that covers all of it' => [[[%w[a b], :failed], [%w[a b c], :passed]], nil],
        'a full pass' => [[[%w[a], :failed], [nil, :passed]], nil],
        'a new failure after a pass' => [[[%w[a], :failed], [%w[a], :passed], [%w[b], :failed]], %w[b]]
      }.freeze

      def test_what_still_has_to_pass
        RUNS.each do |situation, (runs, expected)|
          @history.clear
          runs.each { |files, state| record(files, state) }

          assert_equal [expected, !expected.nil?], [@record.outstanding, @record.failed?], situation
        end
      end

      # Formatting still covers only what the last review that ran was about
      def test_a_failure_that_never_started_adds_what_has_to_pass
        record(%w[a], :failed, seed: 1)
        record(nil, :failed, started: false)

        assert_equal [EVERYTHING, %w[a], 1], [@record.outstanding, @record.requested, @record.seed]
      end

      # Another run could change the file between choosing a tool and running it
      def test_an_answer_stays_the_same_until_something_is_saved
        record(%w[a], :failed)
        assert_predicate @record, :failed?
        FailureRecord.new(@history, :lint).save(Runner::Result.new(tool_key: :lint, command_type: :review, state: :passed))

        assert_equal %w[a], @record.requested
      end

      def test_a_pass_clears_only_failures_from_runs_that_began_before_it
        record(nil, :failed, began_at: 20.0)
        record(nil, :passed, began_at: 10.0)
        assert_predicate @record, :failed?

        record(nil, :passed, began_at: 30.0)
        refute_predicate @record, :failed?
      end

      # An older run that fails last mustn't make a pass from before the newer failure count
      def test_the_newest_failure_decides_which_passes_count
        record(%w[a], :failed, began_at: 20.0)
        record(%w[b], :failed, began_at: 10.0)
        record(nil, :passed, began_at: 15.0)

        assert_equal %w[b a], @record.outstanding
      end

      # Otherwise nothing could clear it until the clock caught up
      def test_a_failure_from_the_future_can_still_be_cleared
        record(nil, :failed, began_at: Time.now.to_f + 3600)
        record(nil, :passed)

        refute_predicate @record, :failed?
      end

      def test_files_outside_the_project_are_left_out
        outside = File.join(@directory, 'a.rb').tap { |path| File.write(path, '') }
        outside = Pathname(File.realpath(outside)).relative_path_from(Dir.pwd)
        record(nil, :failed, stdout: "#{outside}:1: bad\nlib/reviewer.rb:1: bad\n")

        assert_equal ['lib/reviewer.rb'], @record.files
      end

      def test_the_latest_failure_replaces_the_one_before
        record(nil, :failed, stdout: "lib/reviewer.rb:1: problem\n", seed: 1)
        record(%w[a], :failed, seed: 2)

        assert_equal [%w[a], [], 2], [@record.requested, @record.files, @history.get(:lint, :last_seed)]
      end

      def test_a_failure_recorded_by_an_older_version_is_everything
        @history.update(:lint, last_status: :failed, last_failed_files: ['a'])

        assert_equal [EVERYTHING, EVERYTHING, ['a']], [@record.outstanding, @record.requested, @record.files]
        record(%w[b], :failed)
        assert_equal EVERYTHING, @record.outstanding
      end

      # 1.2.0 replaces the entries it knows and leaves the rest, which then describe an older failure
      def test_a_failure_an_older_version_adds_is_everything
        [[], ['b']].each do |files|
          record(%w[a], :failed)
          @history.update(:lint, last_status: :failed, last_failed_files: files)

          assert_equal [EVERYTHING, EVERYTHING], [@record.outstanding, @record.requested], files.inspect
        end
      end

      def test_the_saved_file_can_be_read_again
        record(%w[a], :failed)

        assert_equal %w[a], FailureRecord.new(History.new(file: @history.file), :lint).outstanding
        assert_nil @history.find_problem
      end

      private

      def record(files, state, seed: nil, started: true, stdout: nil, began_at: Time.now.to_f)
        result = Runner::Result.new(tool_key: :lint, command_type: :review, state: state, files: files, stdout: stdout)
        @record.save(result, seed: seed, started: started, began_at: began_at)
      end
    end
  end
end
