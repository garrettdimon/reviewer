# frozen_string_literal: true

require_relative '../output/formatting'

module Reviewer
  class Report
    # Ends a run the same way in every text format: what didn't run and why, one line per reason,
    # then the result. The result is always the last line, so output cut down to its end keeps it.
    class Closing
      include Output::Formatting

      SKIP_REASONS = {
        no_matching_files: 'no matching files',
        does_not_accept_files: 'checks the whole project'
      }.freeze

      attr_reader :report, :output
      private :report, :output

      # @param report [Report] the finished run
      # @param output [Output] the console output handler
      # @param show_output [Boolean] whether to include what each missing tool's command printed
      #
      # @return [Closing]
      def initialize(report, output:, show_output: true)
        @report = report
        @output = output
        @show_output = show_output
      end

      # Prints the closing lines
      #
      # @return [void]
      def print
        output.newline
        print_missing if report.missing?
        SKIP_REASONS.each_key { |reason| print_skipped(reason) }
        print_not_run
        print_retry
        print_failed_preparation
        print_without_tests
        print_not_files
        print_warnings
        print_result
      end

      private

      def printer = output.printer
      def results = report.results
      def blocking = report.blocking_results

      def print_missing
        missing = report.missing_results
        printer.puts(:warning, "#{missing.size} not installed:")
        missing.each do |result|
          printer.puts(:muted, "  #{result.tool_name.ljust(22)}#{result.install}".rstrip)
          print_tool_output(result) if @show_output
        end
        output.newline
      end

      def print_skipped(reason)
        skipped = results.select { |result| result.skipped? && result.reason == reason }
        return if skipped.empty?

        line = "Skipped, #{SKIP_REASONS.fetch(reason)}: #{names(skipped)}"
        printer.puts(:muted, [line, whole_project_command(reason, skipped)].compact.join('. '))
      end

      # Reviewing the whole project is safe to suggest. Formatting it could change unrelated files.
      def whole_project_command(reason, skipped)
        return unless reason == :does_not_accept_files && skipped.all? { |result| result.command_type == :review }

        "To run: rvw #{keys(skipped)}"
      end

      def print_not_run
        not_run = results.select(&:not_run?)
        printer.puts(:muted, "Not run, an earlier tool failed: #{names(not_run)}") if not_run.any?
      end

      # `failed` retries only tools that ran, so a required tool needs its own command, unless another
      # tool failed the run. A run limited to
      # some files gets none, since without them it would check or change something else.
      def print_retry
        required = blocking.select(&:required_missing?)
        return if required.empty? || required.any?(&:files)

        program = required.first.command_type == :format ? 'fmt' : 'rvw'
        printer.puts(:muted, "To retry: #{program} #{keys(required)}")
      end

      def print_failed_preparation
        unprepared = results.select(&:failed_preparation)
        return if unprepared.empty?

        printer.puts(:warning, "Couldn't prepare, so results may be out of date: #{names(unprepared)}")
      end

      def print_without_tests
        printer.puts(:muted, "No matching test: #{report.without_tests.join(', ')}") if report.without_tests.any?
      end

      def print_not_files
        printer.puts(:warning, "Not a file: #{report.not_files.join(', ')}") if report.not_files.any?
      end

      def print_warnings = report.warnings.each { |warning| printer.puts(:warning, warning.warning) }

      def print_result
        style, mark, verdict = outcome
        printer.print(style, "#{mark} #{[verdict, counts].reject(&:empty?).join(blocking.any? ? ', ' : ': ')}")
        printer.puts(:muted, " (#{report.duration.to_f.round(1)}s)")
      end

      # A check mark means something ran and nothing failed the run
      def outcome
        return [:failure, XMARK, blocking_verdict] if blocking.any?
        return [:muted, '-', NO_TOOLS_RAN] if results.none?(&:executed?)

        [:success, CHECKMARK, '']
      end

      def blocking_verdict
        return "#{names(blocking)} failed" if blocking.first.failed?

        "#{names(blocking)} #{blocking.one? ? 'is' : 'are'} required but not installed"
      end

      # A tool named in the verdict isn't counted again
      def counts
        required, others = (results - blocking).partition(&:required_missing?)
        missing = "#{pluralize(required.size, 'required tool')} missing" if required.any?
        [missing, *state_counts(others)].compact.join(', ')
      end

      def state_counts(selected)
        selected.map(&:state).tally.sort_by { |state, _count| Runner::Result::STATES.index(state) }
                .map { |state, count| state_count(state, count) }
      end

      # A test command can pass without running any tests, so what passed is called a tool
      def state_count(state, count)
        counted = state == :passed ? pluralize(count, 'tool') : count
        "#{counted} #{state.to_s.tr('_', ' ')}"
      end

      def names(selected) = selected.map(&:tool_name).join(', ')

      # Escaped, so a key with a space still names one tool
      def keys(selected) = selected.map { |result| result.tool_key.to_s }.shelljoin
    end
  end
end
