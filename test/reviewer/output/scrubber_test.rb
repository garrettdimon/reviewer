# frozen_string_literal: true

require 'test_helper'

module Reviewer
  class Output
    class ScrubTest < Minitest::Test
      REPORT = <<~TEXT
        rake aborted!
        Command failed with status (1): [bin/check]
        /project/Rakefile:2:in 'block in <top (required)>'

        Tasks: TOP => default => test
        (See full trace by running task with --trace)
      TEXT

      def test_removes_rakes_report_of_a_failed_command
        assert_equal "useful error\n", scrub("useful error\n#{REPORT}")
      end

      def test_keeps_what_was_printed_after_rakes_report
        later = "cleanup.rb:42:in 'close': failed (IOError)\n"

        assert_equal "first\n#{later}", scrub("first\n#{REPORT}#{later}")
      end

      # Rake prints the command it runs, so there's always something beside its report
      def test_keeps_rakes_report_when_the_command_printed_no_output
        assert_equal "bin/check\n#{REPORT}", Output.scrub("bin/check\n#{REPORT}", stdout: "\n")
      end

      def test_preserves_an_error_raised_by_rake
        error = "rake aborted!\nNameError: undefined local variable 'oops'"

        assert_equal error, scrub(error)
      end

      def test_handles_text_without_a_report
        assert_equal 'some text without rake aborted', scrub('some text without rake aborted')
        assert_equal '', scrub(nil)
      end

      private

      def scrub(stderr) = Output.scrub(stderr, stdout: '1 failure')
    end
  end
end
