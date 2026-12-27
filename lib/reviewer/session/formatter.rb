# frozen_string_literal: true

require_relative '../output/formatting'

module Reviewer
  class Session
    # Display logic for lifecycle warnings: unrecognized keywords, no matching tools, etc.
    class Formatter
      include Output::Formatting

      MISSING_FILES_MESSAGE = 'The --files option requires at least one file or path.'

      MISSING_TAGS_MESSAGE = 'The --tags option requires at least one tag.'

      BRANCHED_HINT = "'branched' always compares against origin/HEAD and doesn't take a branch name"

      attr_reader :output, :printer
      private :output, :printer

      # Creates a formatter for session lifecycle warnings
      # @param output [Output] the console output handler
      #
      # @return [Formatter]
      def initialize(output)
        @output = output
        @printer = output.printer
      end

      # Reports a usage error. In text, what to do about it comes first so the problem is the last line.
      # @param error [Session::UsageError] what went wrong
      # @param json [Boolean] whether the caller asked for JSON
      #
      # @return [void]
      def usage_error(error, json:)
        return printer.write_raw("#{JSON.pretty_generate(error.to_h)}\n") if json

        output.newline
        error.advice.each { |line| printer.puts(:muted, line) }
        warnings(error.warnings)
        nothing_ran(:failure, XMARK, error.problem)
      end

      # Displays a warning when an unrecognized output format is requested
      # @param value [String] the invalid format name
      # @param known [Array<Symbol>] the valid format options
      #
      # @return [void]
      def invalid_format(value, known)
        printer.puts(:warning, "Unknown format '#{value}', using 'streaming'")
        printer.puts(:muted, "Valid formats: #{known.join(', ')}")
        output.newline
      end

      # Warns on standard error, so JSON on standard output stays valid
      # @param problem [History::Problem, nil] why the history file couldn't be used
      #
      # @return [void]
      def history_problem(problem)
        return unless problem

        Kernel.warn "#{problem}. `rvw failed` may miss failures until you #{problem.fix}, then run the same review again."
      end

      # Displays why a run ended before any tool
      # @param ending [Session::EarlyEnding] the reason and any details
      #
      # @return [void]
      def early_ending(ending)
        output.newline
        ending.details.each { |line| printer.puts(:muted, line) }
        warnings(ending.tools.warnings)
        nothing_ran(:muted, '-', ending.message)
      end

      # Displays the result of declining setup, which leaves nothing to run
      #
      # @return [void]
      def no_configuration = nothing_ran(:muted, '-', 'There is no .reviewer.yml')

      private

      def warnings(found) = found.to_a.each { |warning| printer.puts(:warning, warning.warning) }

      # The last line when no tool was tried. A message can hold line breaks, which would split it, or
      # a name in the locale's encoding, which can't be joined to the mark.
      def nothing_ran(style, mark, reason)
        line = reason.encode(Encoding::UTF_8, invalid: :replace, undef: :replace).split.join(' ')
        printer.puts(style, "#{mark} #{Report::NO_TOOLS_RAN}. #{line}")
      end
    end
  end
end
