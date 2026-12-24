# frozen_string_literal: true

require 'test_helper'

module Reviewer
  class Batch
    class FormatterTest < Minitest::Test
      def setup
        @output = Output.new
        @formatter = Batch::Formatter.new(@output)
      end

      def test_run_summary_shows_tool_names
        entries = [
          { name: 'Rubocop', files: [] },
          { name: 'Reek', files: [] }
        ]
        out, _err = capture_subprocess_io { @formatter.run_summary(entries) }
        assert_match(/Rubocop/, out)
        assert_match(/Reek/, out)
      end

      def test_run_summary_shows_files_under_tool
        entries = [
          { name: 'Rubocop', files: ['lib/reviewer/batch.rb', 'lib/reviewer/command.rb'] }
        ]
        out, _err = capture_subprocess_io { @formatter.run_summary(entries) }
        assert_match(/Rubocop/, out)
        assert_match(%r{lib/reviewer/batch.rb}, out)
        assert_match(%r{lib/reviewer/command.rb}, out)
      end

      def test_run_summary_omits_files_when_empty
        entries = [
          { name: 'Rubocop', files: [] }
        ]
        out, _err = capture_subprocess_io { @formatter.run_summary(entries) }
        assert_match(/Rubocop/, out)
        refute_match(%r{lib/}, out)
      end

      def test_run_summary_skips_output_when_empty
        out, _err = capture_subprocess_io { @formatter.run_summary([]) }
        assert_empty out
      end
    end
  end
end
